import { getMarginEncoder as getOrderMarginEncoder } from "@rivalt/sdk/v03-orders";
/** Synthetic L07 portfolios exercise the actual local SBF session gate. No fills or custody
 * movements are populated as test outcomes. The packed R12 reader is a host layout experiment. */
import assert from "node:assert/strict";
import {
  address,
  AccountRole,
  getAddressEncoder,
  getU16Encoder,
  getU32Encoder,
  getU64Encoder,
  getProgramDerivedAddress,
  lamports,
  type Address,
  type ReadonlyUint8Array,
} from "@solana/kit";
import { AddressLookupTableAccount, PublicKey } from "@solana/web3.js";
import { LiteSVM, FailedTransactionMetadata } from "litesvm";
import * as v from "@rivalt/sdk/v03";
import {
  getMarginEncoder,
  getMarketRiskEntryEncoder,
  type MarketRiskEntryArgs,
} from "../../packages/sdk/src/generatedV03Cross/index.js";
import { getV03MarketRiskEntryDecoder } from "@rivalt/sdk/v03-preparation";
import { fixtureKey } from "./harness.js";
import { signBankTransaction } from "./v03-funding-bank.js";
import {
  assertInstructionError,
  svmInstructionError,
} from "./instruction-errors.js";

const schema = process.env.RIVALT_V03_DURABLE_INTENTS === "1" ? 6 : 5;
const program = v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  wallet = await fixtureKey("cross-session-sweep"),
  addressBytes = getAddressEncoder(),
  id = getU32Encoder(),
  zero = getU16Encoder().encode(0);
const pda = (
  ...seeds: Parameters<typeof getProgramDerivedAddress>[0]["seeds"]
) => getProgramDerivedAddress({ programAddress: program, seeds });
const [domain, db] = await pda("domain", zero),
  unit = 10n ** 12n;
const loader = address("AddressLookupTab1e1111111111111111111111111");
const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
svm.addProgramFromFile(program, process.env.RIVALT_V03_ELF!);
svm.airdrop(wallet.address, lamports(200_000_000n));
const clock = svm.getClock();
clock.slot = 10000n;
clock.unixTimestamp = 10000n;
svm.setClock(clock);
function put(
  key: Address,
  bytes: ReadonlyUint8Array,
  owner = program as Address,
) {
  svm.setAccount({
    address: key,
    programAddress: owner,
    data: Buffer.from(bytes),
    space: BigInt(bytes.length),
    executable: false,
    lamports: lamports(
      svm.minimumBalanceForRentExemption(BigInt(bytes.length)),
    ),
  });
}
put(
  domain,
  v.getDomainEncoder().encode({
    version: schema,
    bump: db,
    id: 0,
    mint: wallet.address,
    vault: domain,
    vaultBump: 1,
    signerBump: 1,
    nextMarket: 32,
  }),
);
const markets: {
  row: MarketRiskEntryArgs;
  risk: Address;
  state: Address;
  riskBytes: Buffer;
}[] = [];
for (let i = 0; i < 32; i++) {
  const n = id.encode(i),
    [market] = await pda("market", n),
    [state, sb] = await pda("mstate", n),
    [risk, rb] = await pda("risk_snap", zero, n);
  const row = {
    version: schema,
    bump: rb,
    profile: 1,
    domain,
    market,
    marketId: i,
    source: wallet.address,
    sourceSequence: 1n,
    publishSlot: clock.slot,
    publishTime: clock.unixTimestamp,
    price: 100_000_000n,
    confidence: 0n,
    confidenceBps: 1,
    configRevision: 1n,
    initialBps: 1000,
    maintenanceBps: 500,
    fundingIndex: 0n,
    fundingEpoch: 1n,
    nextFundingTime: clock.unixTimestamp + 3600n,
    settlementStatus: 0,
    riskPolicyVersion: 1n,
    defaultEpoch: 0n,
    sequence: 1n,
    crossHolds: 0,
    isolatedDefault: false,
  };
  const riskBytes = Buffer.from(getMarketRiskEntryEncoder().encode(row));
  put(risk, riskBytes);
  put(
    state,
    v
      .getMarketStateEncoder()
      .encode({ version: schema, bump: sb, market, revision: 1n, status: 2 }),
  );
  markets.push({ row, risk, state, riskBytes });
}
const named = markets.flatMap((m) => [m.state, m.risk]),
  lut = await fixtureKey("cross-session-table");
const data = Buffer.alloc(56 + 32 * named.length);
data.writeUInt32LE(1);
data.writeBigUInt64LE((1n << 64n) - 1n, 4);
named.forEach((k, i) =>
  Buffer.from(addressBytes.encode(k)).copy(data, 56 + 32 * i),
);
put(lut.address, data, loader);
const table = new AddressLookupTableAccount({
  key: new PublicKey(lut.address),
  state: AddressLookupTableAccount.deserialize(data),
});
const measures = [];
for (const n of [1, 2, 4, 8, 16]) {
  const [margin, bump] = await pda(
    "margin",
    addressBytes.encode(wallet.address),
    id.encode(n),
  );
  const [session] = await pda(
    "liq_session",
    addressBytes.encode(margin),
    getU64Encoder().encode(2n),
  );
  const slots = markets.slice(0, n).map(({ row }, i) => ({
    market: row.marketId,
    q: i % 2 === 0 ? 1n : -1n,
    basis: (i % 2 === 0 ? 1n : -1n) * 100n * unit,
    checkpoint: 0n,
    trading: 0n,
    funding: 0n,
    generation: 1n,
    reservations: 0n, openOrders: 0,
  }));
  const setMargin = (cash: bigint) => {
    const bytes = Buffer.alloc(schema === 6 ? 1698 : 1634);
    Buffer.from(
      (schema === 6 ? getOrderMarginEncoder() : getMarginEncoder()).encode({
        version: schema,
        bump,
        domain,
        owner: wallet.address,
        id: n,
        mode: 1,
        kind: 0,
        homeShard: 0,
        closed: 0,
        cash,
        reserved: 0n,
        children: 0,
        sequence: 1n,
        delegate: wallet.address,
        delegateExpiry: 0n,
        delegateFlags: 0,
        slots,
        liquidationSession: 0n,
      }),
    ).copy(bytes);
    put(margin, bytes);
  };
  const base = v.getBeginCrossLiquidationInstruction({
    domain,
    margin,
    payer: wallet,
    session,
    sessionId: 2n,
  });
  const ix = {
    ...base,
    accounts: [
      ...base.accounts,
      ...named
        .slice(0, 2 * n)
        .map((address) => ({ address, role: AccountRole.READONLY })),
    ],
  };
  const sign = () => signBankTransaction(svm, wallet, [ix], [], [table]);
  const refuses = async (code: number) => {
    const result = svm.sendTransaction((await sign()).tx);
    assert(result instanceof FailedTransactionMetadata, result.toString());
    assertInstructionError(
      svmInstructionError(result),
      code,
      "cross sweep refusal",
    );
    assert(!svm.getAccount(session).exists);
  };
  setMargin(BigInt(5 * n + 1));
  await refuses(6039);
  setMargin(BigInt(5 * n));
  const stale = markets[n - 1];
  put(
    stale.risk,
    getMarketRiskEntryEncoder().encode({
      ...stale.row,
      publishTime: clock.unixTimestamp - 1000n,
    }),
  );
  await refuses(6018);
  put(stale.risk, stale.riskBytes);
  if (n > 1) {
    const omitted = { ...ix, accounts: ix.accounts.slice(0, -1) },
      signed = await signBankTransaction(svm, wallet, [omitted], [], [table]);
    const result = svm.sendTransaction(signed.tx);
    assert(result instanceof FailedTransactionMetadata);
    assertInstructionError(
      svmInstructionError(result),
      6027,
      "missing cross input",
    );
    const duplicate = {
      ...ix,
      accounts: [...ix.accounts, ix.accounts.at(-1)!],
    };
    const repeated = svm.sendTransaction(
      (await signBankTransaction(svm, wallet, [duplicate], [], [table])).tx,
    );
    assert(repeated instanceof FailedTransactionMetadata);
    assertInstructionError(
      svmInstructionError(repeated),
      6008,
      "duplicate cross input",
    );
  }
  const signed = await sign(),
    result = svm.sendTransaction(signed.tx);
  assert(!(result instanceof FailedTransactionMetadata), result.toString());
  const stored = svm.getAccount(session);
  assert(stored.exists);
  assert.equal(v.getPortfolioLiquidationDecoder().decode(stored.data).step, 0n);
  const msg = signed.signed.transaction.message;
  assert(msg.version === 0);
  measures.push({
    legs: n,
    cu: Number(result.computeUnitsConsumed()),
    bytes: signed.wire.length,
    accounts:
      msg.staticAccountKeys.length +
      msg.addressTableLookups.reduce(
        (k, t) => k + t.readonlyIndexes.length + t.writableIndexes.length,
        0,
      ),
    writable:
      msg.staticAccountKeys.length -
      msg.header.numReadonlySignedAccounts -
      msg.header.numReadonlyUnsignedAccounts,
    sessionDataBytes: stored.data.length,
  });
}
function health(entries: Buffer[], positions: bigint[], time: bigint) {
  let equity = 60n * unit,
    maintenanceBps = 0n;
  entries.forEach((entry, i) => {
    const risk = getV03MarketRiskEntryDecoder(schema).decode(entry);
    if (
      risk.marketId !== i ||
      clock.slot - risk.publishSlot > 4000n ||
      risk.publishSlot > clock.slot ||
      time - risk.publishTime > 600n ||
      risk.publishTime > time ||
      time >= risk.nextFundingTime
    )
      throw Error("stale packed entry");
    const q = positions[i],
      p = risk.price * 1_000_000n;
    equity +=
      q * (p - risk.fundingIndex) - q * 98n * unit + BigInt((i % 3) - 1) * unit;
    maintenanceBps += (q < 0n ? -q : q) * p * BigInt(risk.maintenanceBps);
  });
  return { equity, surplusBps: equity * 10000n - maintenanceBps };
}
const packed = [];
for (const width of [8, 16, 32]) {
  const source = markets.slice(0, width),
    positions = source.map((_m, i) => BigInt((i % 5) - 2));
  const bytes = Buffer.concat(source.map((m) => m.riskBytes)),
    stride = source[0].riskBytes.length;
  const split = (b: Buffer) =>
    source.map((_m, i) => b.subarray(i * stride, (i + 1) * stride));
  const equity = positions.reduce(
    (n, q, i) => n + (2n * q + BigInt((i % 3) - 1)) * unit,
    60n * unit,
  );
  const lots = positions.reduce((n, q) => n + (q < 0n ? -q : q), 0n),
    expected = { equity, surplusBps: (equity - lots * 5n * unit) * 10000n };
  assert.deepEqual(
    health(
      source.map((m) => m.riskBytes),
      positions,
      clock.unixTimestamp,
    ),
    expected,
  );
  assert.deepEqual(
    health(split(bytes), positions, clock.unixTimestamp),
    expected,
  );
  const stale = Buffer.from(bytes);
  Buffer.from(
    getMarketRiskEntryEncoder().encode({
      ...source[width / 2].row,
      publishTime: clock.unixTimestamp - 601n,
    }),
  ).copy(stale, (width / 2) * stride);
  assert.throws(
    () => health(split(stale), positions, clock.unixTimestamp),
    /stale packed entry/,
  );
  packed.push({ entries: width, bytes: bytes.length });
}
console.log(JSON.stringify({ measures, packed }, null, 2));
