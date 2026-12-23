/** Disposable GPR8 image only. Two complete cells and one explicit receiver. */
import assert from "node:assert/strict";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import { getMintToInstruction } from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import { getV03MarketRiskEntryDecoder } from "@rivalt/sdk/v03-preparation";
import { getV03IsolatedDecoder } from "./gpr3-layout.js";
import type { Inputs } from "./gpr4.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import {
  type MarketFixture,
  fundReceiver,
  traderEntitlement,
  individualClosure,
  takeoverPages,
} from "./v03-takeover-fixture.js";
import { quoteUnits } from "./v03-profile.js";

const unit = quoteUnits.perAtom;
const write = (address: Address) => ({ address, role: AccountRole.WRITABLE });
const ro = (address: Address) => ({ address, role: AccountRole.READONLY });

export async function funded(
  c: SettlementHarness,
  f: MarketFixture,
  params: Inputs,
  pages: Address[],
  moved: bigint[][],
  touch: (u: MarketFixture["A"], short: boolean) => Instruction,
  pay: Instruction,
) {
  const { domain, ledger, mint, vault, vaultAuthority, payer, k, e, read } = c;
  const { n, users, journal, lane, evidence, batch } = params;
  const { A, C, settlement, send } = f;
  const { market, marketState, risk, layout } = f.input(A);
  const lots = 2n * n + 1n,
    deficit = 13n * n + 34n;
  const funding = {
    ...params.funds,
    domain,
    market,
    ledger,
    mint,
    vault,
    vaultAuthority,
    settlement,
    journal,
  };
  const next = await fundReceiver(
    c,
    f,
    260,
    c.owner,
    c.wallet,
    lots,
    10n * lots,
    0n,
  );
  const { receiverRecord, receiverPosition, receiver } = next;
  const ip = async (k: Address) =>
    getV03IsolatedDecoder(7).decode(await read(k));
  const rec = async (k: Address) =>
    v.getExecutionRecordDecoder().decode(await read(k));
  const topup = (amount: bigint) =>
    v.getTopUpInsuranceInstruction({
      ...funding,
      funder: c.owner,
      source: c.wallet,
      amount,
    });
  assert.equal(await c.token(funding.insuranceVault), 0n);
  await send(
    "fund all but one atom",
    [
      v.getPreparePositionRecordInstruction({
        payer,
        layout,
        margin: receiver,
        position: receiverPosition,
        record: receiverRecord,
      }),
      getMintToInstruction({
        mint,
        token: c.wallet,
        mintAuthority: payer,
        amount: deficit,
      }),
      topup(deficit - 1n),
    ],
    [c.owner],
  );
  await f.refresh(55n);
  const policyRevision = getV03MarketRiskEntryDecoder(7).decode(
    await read(risk),
  ).riskPolicyVersion;
  const seq = (await rec(receiverRecord)).sequence;
  const second = Buffer.alloc(8),
    first = Buffer.alloc(8);
  first.writeBigUInt64LE(1n);
  second.writeBigUInt64LE(2n);
  const receipts = await Promise.all(
    pages.slice(0, 2).map(async (sourcePage, riskShard) => {
      const origin = {
        sourcePage,
        side: 0,
        pageId: 0n,
        offset: 3,
        riskShard,
        incarnation: 1n,
        generation: 2n,
      };
      const receipt = await k(
        "receipt",
        e(domain),
        e(sourcePage),
        Uint8Array.of(3),
        first,
        second,
      );
      return {
        origin,
        receipt,
        progress: await k("receipt_settle", e(receipt)),
      };
    }),
  );
  // Larger group first keeps the receiver on long page zero at both intermediate marks.
  const order = moved[0][2] >= moved[1][2] ? [0, 1] : [1, 0];
  const groups = order.map((i, j) => {
    const ix = v.getLiquidateCohortInstruction({
      ...funding,
      ...next,
      payer,
      marketState,
      risk,
      layout,
      ...receipts[i],
      policyRevision,
      receiverSequence: seq + BigInt(j),
    });
    return {
      ...ix,
      accounts: [
        ...ix.accounts,
        ...[...new Set([pages[i], next.destKey])].map(write),
        ro(evidence),
      ],
    };
  });
  const generation = (await ip(lane.receiverPosition)).core.generation;
  const closure = await individualClosure(c, lane.receiverPosition, generation);
  const single = v.getLiquidateCommittedLaneInsuredInstruction({
    ...funding,
    ...next,
    payer,
    marketState,
    risk,
    layout,
    margin: lane.receiver,
    position: lane.receiverPosition,
    record: lane.receiverRecord,
    generation,
    closure,
    policyRevision,
    traderSequence: (await rec(lane.receiverRecord)).sequence,
    receiverSequence: seq + 2n,
  });
  const transaction = [
    ...groups,
    {
      ...single,
      accounts: [
        // GPR3 makes the risk entry writable on the shared takeover context.
        ...single.accounts.map((a) => (a.address === risk ? write(risk) : a)),
        ro(lane.capacity),
        ...takeoverPages(settlement, [lane.destKey, next.destKey]),
      ],
    },
  ];
  const included = new Set(
    transaction.flatMap((ix) => ix.accounts.map((a) => a.address)),
  );
  assert(
    !users.some((u) =>
      [u.margin, u.position, u.record].some((k) => included.has(k)),
    ),
  );
  const snapshot = () =>
    Promise.all(
      [
        ledger,
        vault,
        receiverPosition,
        receiverRecord,
        lane.receiverPosition,
        lane.receiverRecord,
        ...pages,
        journal,
        funding.insuranceVault,
        funding.insurance,
        settlement,
        evidence,
        risk,
      ].map((k) => read(k)),
    );
  const old = await snapshot(),
    pre = await f.cl(),
    tokens = await c.token(vault);
  await send("short one rolls back both cells", transaction, [], 6037);
  assert.deepEqual(await snapshot(), old);
  for (const a of [
    ...receipts.flatMap((r) => [r.receipt, r.progress]),
    closure,
  ])
    assert(!(await c.h.read(a)));
  await send("last atom", [topup(1n)], [c.owner]);
  await send("two cells and committed receiver", transaction);
  const post = await f.cl();
  assert.equal(await c.token(vault), tokens + deficit);
  assert.equal(await c.token(funding.insuranceVault), 0n);
  assert.equal((await ip(lane.receiverPosition)).core.q, 0n);
  assert.equal((await ip(receiverPosition)).core.q, lots);
  assert.equal(pre.activeAtoms - post.activeAtoms, 53n * n - 1n);
  assert.equal(post.settlementAtoms - pre.settlementAtoms, 33n * lots);
  const pool = async () =>
    v.getSettlementShardDecoder().decode(await read(settlement)).poolSubatoms;
  const draws = await Promise.all(
    receipts.map(async ({ receipt }, i) => {
      const frozen = v
        .getLiquidationReceiptDecoder()
        .decode(await read(receipt));
      assert.equal(BigInt(frozen.cell.members), moved[i][0]);
      assert.equal(frozen.cell.q, moved[i][2]);
      assert.equal(frozen.drawAtoms * unit, -frozen.equity);
      return frozen.drawAtoms;
    }),
  );
  assert.equal(draws[0] + draws[1], deficit - 3n * n);
  await send("old flat after insured wave", [pay], [C.signer]);
  assert.equal((await ip(C.position)).cash, 43n);
  await f.refresh(96n);
  await c.main.flush();
  const requests = await Promise.all(
    users.map(async (u, i) => {
      if (BigInt(i) >= n) return { payer, signers: [], ixs: [touch(u, true)] };
      const { receipt, progress } = receipts[u.shard];
      const ix = v.getMaterializeReceiptInstruction({
        domain,
        market,
        ledger,
        margin: u.margin,
        position: u.position,
        record: u.record,
        receipt,
        progress,
      });
      return {
        payer,
        signers: [],
        ixs: [
          {
            ...ix,
            accounts: [
              ...ix.accounts,
              write(await traderEntitlement(c, u)),
              ...(i ? [ro(evidence)] : []),
            ],
          },
        ],
      };
    }),
  );
  const delayed = requests[1].ixs[0];
  await send(
    "missing prior seal",
    [
      {
        ...delayed,
        accounts: delayed.accounts!.filter((a) => a.address !== evidence),
      },
    ],
    [],
    6034,
  );
  await batch("convert", requests.reverse());
  for (let i = 0; i < users.length; i += 60) {
    const res = await c.main.rpc.call("getMultipleAccounts", [
      users.slice(i, i + 60).map((u) => u.position),
      { encoding: "base64", commitment: "confirmed" },
    ]);
    for (const [j, a] of res.value.entries()) {
      const pos = getV03IsolatedDecoder(7).decode(
        Buffer.from(a.data[0], "base64"),
      );
      assert.deepEqual(
        [pos.core.q, pos.cash, pos.core.trading],
        BigInt(i + j) < n ? [0n, 0n, 0n] : [-1n, 23n, 24n * unit],
      );
    }
  }
  await send(
    "finalize both groups",
    receipts.map(({ receipt, progress }) =>
      v.getFinalizeReceiptInstruction({ ...funding, receipt, progress }),
    ),
  );
  for (const [i, r] of receipts.entries()) {
    const progress = v
      .getLiquidationSettlementDecoder()
      .decode(await read(r.progress));
    assert.deepEqual(
      [
        progress.paidUnits,
        progress.remaining,
        progress.finalized,
        progress.writtenOffUnits,
      ],
      [0n, 0, true, draws[i] * unit],
    );
  }
  assert.equal(await pool(), 33n * lots * unit);
  assert.equal((await f.cl()).settlementAtoms, post.settlementAtoms - 3n);
  assert.equal((await ip(receiverPosition)).core.q, lots);
  return {
    draws,
    order,
    lots,
    deficit,
    principal: 10n * lots,
    settled: 33n * lots,
    oldLocked: (24n * n) / 3n,
    memberWrites: 0,
  };
}
