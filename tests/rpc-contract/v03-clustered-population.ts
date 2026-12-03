/** R08/L01. Each user owns a fresh funded token account, isolated position and signing key. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import {
  address,
  getAddressEncoder,
  getProgramDerivedAddress,
  getI128Decoder,
  getU128Decoder,
  lamports,
  type Address,
  type Instruction,
} from "@solana/kit";
import { AddressLookupTableAccount, PublicKey, Keypair } from "@solana/web3.js";
import { getCreateAccountInstruction } from "@solana-program/system";
import {
  TOKEN_PROGRAM_ADDRESS,
  getInitializeAccount3Instruction,
  getMintToInstruction,
  getTokenDecoder,
} from "@solana-program/token";
import { FailedTransactionMetadata } from "litesvm";
import * as v from "@rivalt/sdk/v03";
import {
  buildV03MarketOrder,
  type V03NomineeAccounts,
} from "@rivalt/sdk/v03-execution";
import {
  getV03MarginDecoder, getV03IsolatedDecoder,
  riskPageAddress,
  riskDirectoryPath,
  isolatedPositionShard,
  type RiskPage,
} from "@rivalt/sdk/v03-preparation";
import { forkFundingBank, signBankTransaction } from "./v03-funding-bank.js";
import { payerKey } from "./harness.js";
import {
  assertInstructionError,
  svmInstructionError,
} from "./instruction-errors.js";
const dir = process.env.RIVALT_RUN_DIR! + "/fills",
  bank = JSON.parse(readFileSync(dir + "/cluster-bank.json", "utf8"));
const svm = forkFundingBank(bank),
  payer = await payerKey(),
  scale = 10n ** 12n;
const owner = await Keypair.fromSeed(
  createHash("sha256").update("rivalt/v0.3/local-only/custody-owner").digest(),
);
const bytes = (k: Address) => {
  const a = svm.getAccount(k);
  assert(a.exists, k);
  return Buffer.from(a.data);
};
const clock = svm.getClock(),
  clockBytes = bytes(bank.clock);
clock.slot = clockBytes.readBigUInt64LE(0);
clock.unixTimestamp = clockBytes.readBigInt64LE(32);
svm.setClock(clock);
const table = new AddressLookupTableAccount({
  key: new PublicKey(bank.table),
  state: AddressLookupTableAccount.deserialize(bytes(bank.table)),
});
const layout = v.getRiskLayoutDecoder().decode(bytes(bank.layout));
const {genesis,version: schema,signatureVersion} = v.getOrderSigningDomainDecoder().decode(bytes(bank.signing));
assert.equal(schema,signatureVersion);
assert.equal(layout.shards, bank.shards);
assert.equal(layout.cohortBaseCap, 1000n);
const ledger = () => v.getCashLedgerDecoder().decode(bytes(bank.ledger));
const vault = () => getTokenDecoder().decode(bytes(bank.vault)).amount;
const initial = ledger(),
  originalPhysical = vault(),
  originalFees = v.getFeeLaneDecoder().decode(bytes(bank.fees));
const pk = getAddressEncoder();
const pda = async (...seeds: (string | Uint8Array)[]) =>
  (
    await getProgramDerivedAddress({
      programAddress: v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
      seeds,
    })
  )[0];
const account = (a: Address) => Uint8Array.from(pk.encode(a));
const userKey = (id: number, role: string) =>
  Keypair.fromSeed(
    createHash("sha256")
      .update("rivalt/v03/R08/" + role + "/" + id)
      .digest(),
  );
const funded = 1001n,
  resources: object[] = [];
svm.airdrop(payer.address, lamports(500_000_000_000n));
async function submit(
  ix: Instruction[],
  signers: Keypair[] = [],
  withTable = false,
  err?: number,
) {
  const { signed, wire, tx } = await signBankTransaction(
    svm,
    payer,
    ix,
    signers,
    withTable ? [table] : [],
  );
  const result = svm.sendTransaction(tx);
  if (err !== undefined) {
    assert(result instanceof FailedTransactionMetadata);
    assertInstructionError(
      svmInstructionError(result),
      err,
      "funded primary cohort cap",
    );
  } else
    assert(!(result instanceof FailedTransactionMetadata), result.toString());
  const meta =
    result instanceof FailedTransactionMetadata ? result.meta() : result;
  const msg = signed.transaction.message;
  assert(msg.version === 0);
  const staticCount = msg.staticAccountKeys.length,
    lookups = msg.addressTableLookups;
  const loaded = meta.toString().match(/loaded_accounts_data_size: (\d+)/);
  assert(loaded);
  return {
    cu: Number(meta.computeUnitsConsumed()),
    bytes: wire.length,
    keys:
      staticCount +
      lookups.reduce(
        (n, l) => n + l.readonlyIndexes.length + l.writableIndexes.length,
        0,
      ),
    writable:
      staticCount -
      msg.header.numReadonlySignedAccounts -
      msg.header.numReadonlyUnsignedAccounts +
      lookups.reduce((n, l) => n + l.writableIndexes.length, 0),
    loaded: Number(loaded[1]),
  };
}
const configs = new Map<Address, RiskPage>();
async function prepare(page: RiskPage) {
  const key = await riskPageAddress(page);
  if (configs.has(key)) return key;
  const path = await riskDirectoryPath(page);
  if (!svm.getAccount(path[0].address).exists)
    await submit([
      v.getPrepareDirectoryRootInstruction({
        payer,
        layout: bank.layout,
        node: path[0].address,
        side: Number(page.side === "short"),
        shard: page.shard,
      }),
    ]);
  const children = path
    .slice(1)
    .flatMap((node, i) =>
      svm.getAccount(node.address).exists
        ? []
        : [
            v.getPrepareDirectoryChildInstruction({
              payer,
              parent: path[i].address,
              node: node.address,
              level: node.level,
              prefix: node.prefix,
            }),
          ],
    );
  for (let i = 0; i < children.length; i += 5)
    await submit(children.slice(i, i + 5));
  await submit([
    v.getPrepareTickPageInstruction({
      payer,
      leaf: path[10].address,
      page: key,
      pageId: page.index,
    }),
  ]);
  configs.set(key, page);
  return key;
}
type Trader = {
  signer: Keypair;
  margin: Address;
  position: Address;
  record: Address;
  shard: number;
};

async function provision(id: number): Promise<Trader> {
  const signer = await userKey(id, "wallet"),
    token = await userKey(id, "token");
  const margin = await pda(
    "margin",
    account(signer.address),
    new Uint8Array(4),
  );
  const position = await pda(
      "iso",
      account(margin),
      new Uint8Array(4),
      new Uint8Array(2),
    ),
    record = await pda("exec", account(position));
  svm.airdrop(signer.address, lamports(100_000_000n));
  await submit(
    [
      getCreateAccountInstruction({
        payer,
        newAccount: token,
        lamports: svm.minimumBalanceForRentExemption(165n),
        space: 165n,
        programAddress: TOKEN_PROGRAM_ADDRESS,
      }),
      getInitializeAccount3Instruction({
        account: token.address,
        mint: bank.mint,
        owner: signer.address,
      }),
      getMintToInstruction({
        mint: bank.mint,
        token: token.address,
        mintAuthority: payer,
        amount: funded,
      }),
    ],
    [token],
  );
  await submit(
    [
      v.getCreateMarginInstruction({
        owner: signer,
        domain: bank.domain,
        margin,
        id: 0,
        mode: 0,
      }),
      v.getCreateIsolatedPositionInstruction({
        owner: signer,
        margin,
        market: bank.market,
        position,
        subId: 0,
      }),
      v.getPreparePositionRecordInstruction({
        payer,
        layout: bank.layout,
        margin,
        position,
        record,
      }),
    ],
    [signer],
  );
  const l = ledger(),
    physical = vault();
  await submit(
    [
      v.getDepositInstruction({
        owner: signer,
        domain: bank.domain,
        vaultAuthority: bank.vaultAuthority,
        vault: bank.vault,
        mint: bank.mint,
        wallet: token.address,
        ledger: bank.ledger,
        margin,
        amount: funded,
      }),
      v.getMoveIsolatedCashInstruction({
        owner: signer,
        margin,
        position,
        amount: funded,
        toPosition: true,
      }),
    ],
    [signer],
    true,
  );
  assert.equal(vault() - physical, funded);
  assert.equal(ledger().activeAtoms - l.activeAtoms, funded);
  assert.equal(getV03IsolatedDecoder(schema).decode(bytes(position)).cash, funded);
  assert.equal(getTokenDecoder().decode(bytes(token.address)).amount, 0n);
  const shard = await isolatedPositionShard(position, 0, layout.shards, schema);
  assert.equal(
    v.getExecutionRecordDecoder().decode(bytes(record)).shard,
    shard,
  );
  return { signer, margin, position, record, shard };
}
const config = (side: RiskPage["side"], shard: number): RiskPage => ({
  market: 0,
  side,
  shard,
  index: side === "long" ? -1n : 0n,
});
const base = {
  domain: bank.domain,
  signing: bank.signing,
  market: bank.market,
  marketState: bank.marketState,
  risk: bank.risk,
  layout: bank.layout,
  budget: bank.budget,
  fees: bank.fees,
  ledger: bank.ledger,
};
async function fill(
  trader: Trader,
  maker: V03NomineeAccounts & { shard: number },
  buy: boolean,
  price: bigint,
  expected?: number,
) {
  const ma = getV03MarginDecoder(schema).decode(bytes(trader.margin)),
    r = v.getExecutionRecordDecoder().decode(bytes(trader.record)),
    ip = getV03IsolatedDecoder(schema).decode(bytes(trader.position));
  const pages = [config("long", trader.shard), config("short", maker.shard)];
  for (const page of pages) await prepare(page);
  const intent = {
    schema,
    signatureVersion,
    genesis,
    market: 0,
    buy,
    quantity: 1n,
    allIn: buy ? price + 1n : price - 1n,
    maxFee: 1n,
    expectedMarginSequence: ma.sequence,
    expectedSequence: r.sequence,
    expectedGeneration: ip.core.generation,
    nonce: r.orderNonce,
    expirySlot: clock.slot + 4000n,
    expiryTime: clock.unixTimestamp + 600n,
    candidates: [
      {
        id: maker.id,
        authorityEpoch: 1n,
        controlEpoch: 1n,
        shapeEpoch: 1n,
        depthEpoch: 1n,
        exactLots: 1n,
      },
    ],
  };
  const ix = await buildV03MarketOrder(
    "explicit",
    {
      ...base,
      signer: trader.signer,
      margin: trader.margin,
      record: trader.record,
      intent,
    },
    { nominees: [maker], traderPosition: trader.position, pages },
  );
  return submit([ix], [trader.signer], true, expected);
}
const users: Trader[] = [],
  counts = Array<number>(bank.shards).fill(0),
  maker = bank.maker;
const probe: Trader = {
  signer: owner,
  margin: bank.probe.traderMargin,
  position: bank.probe.traderPos,
  record: bank.probe.traderRecord,
  shard: await isolatedPositionShard(bank.probe.traderPos, 0, bank.shards, schema),
};
let probeFees = 0n;
function wholeLedger(n: number, deposits = n) {
  const l = ledger(),
    feeCount = BigInt(n) + probeFees;
  assert.equal(
    l.activeAtoms,
    initial.activeAtoms + funded * BigInt(deposits) - feeCount,
  );
  assert.equal(l.feeAtoms, initial.feeAtoms + feeCount);
  assert.equal(l.settlementAtoms, initial.settlementAtoms);
  assert.equal(vault(), originalPhysical + funded * BigInt(deposits));
  const fees = v.getFeeLaneDecoder().decode(bytes(bank.fees));
  assert.equal(
    fees.insuranceAtoms +
      fees.protocolAtoms -
      originalFees.insuranceAtoms -
      originalFees.protocolAtoms,
    feeCount,
  );
}
async function reconcile(n: number) {
  let total = 0n,
    claims = 0n,
    alloc = 0n;
  const sums = new Map<
    string,
    { q: bigint; w: bigint; cash: bigint; members: number; gen: bigint }
  >();
  for (const position of [...users.map((u) => u.position), maker.position]) {
    const ip = getV03IsolatedDecoder(schema).decode(bytes(position)),
      p = ip.core;
    const record = v
      .getExecutionRecordDecoder()
      .decode(bytes(await pda("exec", account(position))));
    const key = await riskPageAddress(
      config(p.q > 0n ? "long" : "short", record.shard),
    );
    const expected = config(p.q > 0n ? "long" : "short", await isolatedPositionShard(position, 0, bank.shards, schema));
    assert.equal(record.shard, expected.shard);
    assert.equal(record.pageId, expected.index);
    assert(configs.has(key));
    const point = key + "/" + record.offset;
    const prev = sums.get(point) ?? {
      q: 0n,
      w: 0n,
      cash: 0n,
      members: 0,
      gen: record.cohortGeneration,
    };
    assert.equal(record.cohortGeneration, prev.gen);
    const w = p.basis - ip.cash * scale - p.trading - p.funding - p.checkpoint;
    prev.q += p.q;
    prev.w += w;
    prev.cash += schema >= 3 ? ip.cash * scale : ip.cash;
    prev.members++;
    sums.set(point, prev);
    total += p.q;
    claims +=
      p.q * 98n * scale - p.basis + p.trading + p.funding + p.checkpoint;
    alloc += ip.cash;
  }
  assert.equal(total, 0n);
  assert.equal(claims, 0n);
  assert.equal(alloc, 100_000n + 1000n * BigInt(n));
  for (const [key] of configs) {
    const raw = bytes(key),
      head = v.getRiskTickPageDecoder().decode(raw);
    let mask = 0n;
    for (let i = 0; i < 64; i++) {
      const want = sums.get(key + "/" + i),
        off = 41 + i * 60;
      assert.deepEqual(
        [
          raw.readUInt32LE(off),
          getI128Decoder().decode(raw, off + 12),
          getI128Decoder().decode(raw, off + 28),
          getU128Decoder().decode(raw, off + 44),
        ],
        [want?.members ?? 0, want?.q ?? 0n, want?.w ?? 0n, want?.cash ?? 0n],
      );
      if (want) {
        assert.equal(raw.readBigUInt64LE(off + 4), want.gen);
        mask |= 1n << BigInt(i);
      }
    }
    assert.equal(head.occupied, mask);
  }
  wholeLedger(n);
}
const start = performance.now();
for (let n = 1; n <= 1001; n++) {
  const user = await provision(n);
  if (n === 1001) {
    const keys = [
      user.position,
      user.record,
      user.margin,
      maker.position,
      maker.record,
      maker.lane,
      bank.ledger,
      bank.vault,
      bank.fees,
      ...configs.keys(),
    ];
    const before = keys.map(bytes);
    await fill(
      user,
      maker,
      true,
      98n,
      v.RIVALT_V03_CLEARING_ERROR__COHORT_FULL,
    );
    assert.deepEqual(keys.map(bytes), before);
    wholeLedger(1000, 1001);
    break;
  }
  await fill(user, maker, true, 98n);
  users.push(user);
  counts[user.shard]++;
  const ip = getV03IsolatedDecoder(schema).decode(bytes(user.position)),
    provider = getV03IsolatedDecoder(schema).decode(bytes(maker.position));
  assert.deepEqual(
    [
      ip.core.q,
      ip.core.basis,
      ip.cash,
      provider.core.q,
      provider.core.basis,
      provider.cash,
    ],
    [1n, 98n * scale, 1000n, -BigInt(n), -98n * scale * BigInt(n), 100_000n],
  );
  wholeLedger(n);
  if ([1, 100, 1000].includes(n)) {
    await reconcile(n);
    const open = await fill(probe, bank.probe.maker, true, 99n);
    assert.equal(getV03IsolatedDecoder(schema).decode(bytes(probe.position)).core.q, 1n);
    const close = await fill(probe, bank.probe.maker, false, 99n);
    const probeState = getV03IsolatedDecoder(schema).decode(bytes(probe.position));
    assert.deepEqual([probeState.core.q, probeState.core.basis], [0n, 0n]);
    assert.equal(v.getExecutionRecordDecoder().decode(bytes(probe.record)).indexed, 0);
    probeFees += 2n;
    resources.push({ openTraders: n, open, close });
    await reconcile(n);
    console.log("Reconciled " + n + " distinct funded wallets");
  }
}
assert.equal(new Set(users.map((u) => u.signer.address)).size, 1000);
assert(counts.every((n) => n > 0));
writeFileSync(
  dir + "/cluster-results.json",
  JSON.stringify(
    {
      runtime: "signed LiteSVM",
      wallets: users.length,
      shards: layout.shards,
      counts,
      resources,
      capRefusal: 6024,
      preparedPages: configs.size,
      elapsedMs: performance.now() - start,
    },
    null,
    2,
  ),
);
