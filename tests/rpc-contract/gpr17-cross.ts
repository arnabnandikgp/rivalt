/** Reachability control for the cross-margin economic comparison. Unmodified A image. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { writeFileSync } from "node:fs";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import { getMintToInstruction } from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import {
  getV03MarginDecoder,
  getV03IsolatedDecoder,
  getV03MarketRiskEntryDecoder,
} from "@rivalt/sdk/v03-preparation";
import { fundReceiver } from "./v03-takeover-fixture.js";
import { journals } from "./gpr17-journal.js";
import { saveChain } from "./gpr16-runtime.js";
import { createCounterpartyFixture } from "./v03-counterparty-rpc.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

const u64 = (n: bigint) => {
  const b = Buffer.alloc(8);
  b.writeBigUInt64LE(n);
  return b;
};
const include = (
  ix: Instruction,
  keys: Address[],
  role = AccountRole.READONLY,
): Instruction => ({
  ...ix,
  accounts: [...ix.accounts!, ...keys.map((address) => ({ address, role }))],
});

export async function run(
  c: SettlementHarness,
  attach: (id: number) => Promise<unknown>,
) {
  const {
    domain,
    owner,
    governance,
    protocol,
    payer,
    mint,
    wallet,
    read,
    k,
    e,
    num,
    zero,
  } = c;
  const scale = 10n ** 12n;
  const size = { lots: 4n, depth: 48n, shards: 1, collateral: 600n };
  await attach(10);
  await attach(11);
  const btc = await createCounterpartyFixture(c, 10, undefined, {
    ...size,
    balances: [31n, 31n, 31n],
  });
  const eth = await createCounterpartyFixture(c, 11, undefined, {
    ...size,
    balances: [11n, 31n, 61n],
  });
  const { A, B, C, send, id } = eth;
  const input = eth.input(A);
  const { market, risk } = input;
  const margin = await c.root(owner.address, 86);
  const record = await c.rec(margin);
  const role = await k(
    "role",
    zero,
    num(id),
    Uint8Array.of(2),
    e(owner.address),
  );
  const insurance = await k("ins", num(id)),
    insuranceVault = await k("ins_vault", num(id), e(mint));
  const journal = await k("ins_journal", e(domain), num(id), zero);
  await send(
    "fund two-market participant",
    [
      v.getCreateMarginInstruction({ owner, domain, margin, id: 86, mode: 1 }),
      getMintToInstruction({
        mint,
        token: wallet,
        mintAuthority: payer,
        amount: 32n,
      }),
      c.moveDeposit(owner, wallet, margin, 32n),
      v.getPrepareCrossRecordInstruction({ payer, margin, record }),
    ],
    [owner],
  );
  await send(
    "authorize A with zero drawable insurance",
    [
      v.getGrantRoleInstruction({
        governance,
        protocol,
        domain,
        market,
        role,
        tag: 2,
        key: owner.address,
        expiry: 4_000_000_000n,
      }),
      v.getInitializeInsuranceJournalInstruction({
        governance,
        protocol,
        domain,
        market,
        insurance,
        journal,
        limit: 0n,
      }),
    ],
    [governance],
  );
  const account = async () => getV03MarginDecoder(7).decode(await read(margin));
  const rec = async (key: Address) =>
    v.getExecutionRecordDecoder().decode(await read(key));
  const ip = async (key: Address) =>
    getV03IsolatedDecoder(7).decode(await read(key));
  const policy = async (key: Address) =>
    getV03MarketRiskEntryDecoder(7).decode(await read(key));
  const opening = async (
    f: typeof btc,
    price: bigint,
    seller: typeof A,
    peers: (typeof btc)[],
  ) => {
    await f.reprice(price);
    const page = [
      { market: f.id, side: "short" as const, shard: 0, index: 0n },
    ];
    const buy = await c.order(true, 1n, price + 1n, [1n], true, page, {
      marketId: f.id,
      nominees: [f.maker],
      crossMargin: margin,
      otherMarkets: peers.map((p) => ({ state: p.marketState, risk: p.risk })),
    });
    const sell = await c.order(false, 1n, price - 1n, [1n], false, page, {
      marketId: f.id,
      nominees: [f.maker],
      isolatedMargin: seller.margin,
      isolatedPosition: seller.position,
      traderSigner: seller.signer,
      fee: 1n,
    });
    await send(
      "funded cross entry " + f.id,
      [buy, sell],
      [owner, seller.signer],
    );
    assert.equal((await ip(f.maker.position)).core.q, 0n);
  };
  const cap = await fundReceiver(
    c,
    btc,
    200,
    btc.C.signer,
    btc.C.wallet.address,
    1n,
    30n,
    1n,
  );
  await btc.send("prepare independent BTC receiver", [
    v.getPreparePositionRecordInstruction({
      payer,
      layout: btc.input(btc.A).layout,
      margin: cap.receiver,
      position: cap.receiverPosition,
      record: cap.receiverRecord,
    }),
  ]);
  await opening(btc, 100n, btc.B, []);
  await opening(eth, 60n, C, [btc]);
  await eth.reprice(100n);
  await eth.relay(A, B, 100n, false, 1n);
  await eth.refresh(80n);
  await btc.refresh(71n);
  const positions = [A, B, C, btc.B, btc.maker, eth.maker];
  const history = [];
  const capture = async (label: string) => {
    const cross = await account();
    const { market, maxAbsBase, reservedBase, stressAtoms, exitAfter, active } =
      v.getBackstopCapacityDecoder().decode(await read(cap.capacity));
    const { cash, core } = await ip(cap.receiverPosition);
    assert.deepEqual(
      [
        market,
        maxAbsBase,
        reservedBase,
        stressAtoms,
        exitAfter,
        active,
        cash,
        core.q,
      ],
      [10, 1n, 0n, 1n, 0n, 1, 30n, 0n],
    );
    const rows = await Promise.all(
      positions.map(async (actor) => {
        const { cash, core } = await ip(actor.position);
        return {
          cash,
          market: core.market,
          q: core.q,
          basis: core.basis,
          trading: core.trading,
          funding: core.funding,
          checkpoint: core.checkpoint,
        };
      }),
    );
    const legs = cross.slots.filter((s) => s.q !== 0n);
    assert.equal(cross.cash, 30n);
    assert.deepEqual(
      legs.map((s) => [s.market, s.q, s.basis]),
      [
        [10, 1n, 100n * scale],
        [11, 1n, 60n * scale],
      ],
    );
    const inputs = await Promise.all(
      [btc, eth].map(async (f) => {
        const s = await policy(f.risk);
        return {
          id: f.id,
          price: s.price,
          index: s.fundingIndex,
          hold: s.settlementStatus,
          maintenance: s.maintenanceBps,
          initial: s.initialBps,
          pool: v.getSettlementShardDecoder().decode(await read(f.settlement))
            .poolSubatoms,
        };
      }),
    );
    let equity = cross.cash * scale,
      mm = 0n;
    for (const [i, a] of inputs.entries()) {
      const { q, basis, trading, funding, checkpoint } = legs[i];
      const price = a.price * 1000000n;
      equity += q * (price - a.index) - basis + trading + funding + checkpoint;
      mm += (price * BigInt(a.maintenance)) / 10000n;
      const peers = rows.filter((r) => r.market === a.id);
      assert.equal(
        peers.reduce((n, p) => n + p.q, q),
        0n,
      );
      assert.equal(
        peers.reduce(
          (n, p) =>
            n +
            p.q * (price - a.index) -
            p.basis +
            p.trading +
            p.funding +
            p.checkpoint,
          q * (price - a.index) - basis + trading + funding + checkpoint,
        ),
        a.pool,
      );
    }
    assert.equal(equity, 21n * scale);
    assert.equal(mm, (755n * scale) / 100n);
    const cl = await eth.cl(),
      vault = await c.token(c.vault);
    assert.equal(vault, cl.activeAtoms + cl.settlementAtoms + cl.feeAtoms + 7n);
    return {
      label,
      receiver: {
        market,
        maxAbsBase,
        reservedBase,
        stressAtoms,
        exitAfter,
        active,
        cash,
        q: core.q,
      },
      rows,
      inputs,
      legs,
      cash: cross.cash,
      equity,
      mm,
      active: cl.activeAtoms,
      settled: cl.settlementAtoms,
      vault,
    };
  };
  history.push(await capture("shock"));
  const evidence = await k("default_case", e(domain), num(id), u64(1n));
  await send("commit hold on ETH", [
    include(
      v.getRecordDefaultPendingInstruction({
        ...input,
        payer,
        position: A.position,
        evidence,
        epoch: 1n,
      }),
      [eth.keys[0]],
    ),
  ]);
  const deficit = v
    .getDefaultCaseDecoder()
    .decode(await read(evidence)).deficit;
  assert.equal(deficit, 10n * scale);
  history.push(await capture("hold"));
  const authorization = await k("adl_auth", e(evidence), e(role), u64(1n));
  const permit = v.getAuthorizeEmergencyAdlInstruction({
    ...input,
    guardian: owner,
    role,
    position: A.position,
    evidence,
    authorization,
    nonce: 1n,
    keeper: payer.address,
    expiresAt: 3999999999n,
    namedBackstop: null,
    reportDigest: createHash("sha256")
      .update(
        c.serialized({
          evidence,
          insuranceVault,
          balance: await c.token(insuranceVault),
          journal,
          deficit,
        }),
      )
      .digest(),
  });
  await send(
    "A guardian confirms no receiver",
    [include(permit, [eth.keys[0]])],
    [owner],
  );
  const pair = v.getAdlPairInstruction({
    ...input,
    writableWitnesses: [],
    keeper: payer,
    evidence,
    role,
    authorization,
    position: A.position,
    opposite: B.margin,
    oppositePosition: B.position,
    oppositeRecord: B.record,
    settlement: eth.settlement,
    vault: c.vault,
    ledger: c.ledger,
    insurance,
    insuranceVault,
    journal,
    sourceSequence: (await rec(A.record)).sequence,
    oppositeSequence: (await rec(B.record)).sequence,
    oppositeGeneration: (await ip(B.position)).core.generation,
  });
  await send("A matched bankruptcy pair", [
    include(pair, [eth.keys[0], eth.keys[1]], AccountRole.WRITABLE),
  ]);
  assert.equal((await ip(B.position)).core.trading, 10n * scale);
  history.push(await capture("paired"));
  const sessionId = (await account()).sequence + 1n;
  const session = await k("liq_session", e(margin), u64(sessionId));
  const begin = v.getBeginCrossLiquidationInstruction({
    payer,
    margin,
    domain,
    session,
    sessionId,
  });
  await send(
    "A retains healthy two-market account",
    [include(begin, [btc.marketState, btc.risk, eth.marketState, eth.risk])],
    [],
    6039,
  );
  history.push(await capture("after-refusal"));
  const shock = history[0];
  const projection = [
    Number(shock.cash),
    Number(shock.inputs[0].price / 1000000n),
    Number(deficit / scale),
    Number(shock.receiver.maxAbsBase),
  ];
  assert.deepEqual(projection, [30, 71, 10, 1]);
  const experiments = await journals(payer, projection, { c, send });
  await c.main.flush();
  const chain = await saveChain(c);
  const data = {
    history,
    projection,
    experiments,
    chain,
    checks: c.main.checks,
  };
  writeFileSync(c.dir + "/cross17.json", c.serialized(data));
  console.log("cross17", c.main.checks.length, chain.blocks);
}
