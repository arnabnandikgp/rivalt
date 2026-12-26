/** Signed maker retirement and source-owned fractional insurance after exclusive lane losses. */
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { AccountRole, type Address } from "@solana/kit";
import * as v from "@rivalt/sdk/v03";
import { getFeeCounterDecoder } from "@rivalt/sdk/unified";
import { marketFeeCounters } from "@rivalt/sdk/unified-execution";
import {
  getV03MarginDecoder,
  getV03MarketRiskEntryDecoder,
  getV03IsolatedDecoder,
} from "@rivalt/sdk/v03-preparation";
import * as oracle from "@rivalt/sdk/v03-test-oracle";
import {
  riskPageAddress,
  riskDirectoryPath,
} from "@rivalt/sdk/v03-preparation";
import { createCounterpartyFixture } from "./v03-counterparty-rpc.js";
import {
  fundReceiver,
  individualClosure,
  takeoverPages,
} from "./v03-takeover-fixture.js";
import { clearingSchema, quoteUnits } from "./v03-profile.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

export async function verifyMakerTakeover(c: SettlementHarness) {
  assert(clearingSchema >= 3);
  const {
    read,
    payer,
    domain,
    vault,
    ledger,
    mint,
    governance,
    protocol,
    k,
    e,
    num,
    zero,
  } = c;
  const ip = async (key: Address) =>
    getV03IsolatedDecoder(clearingSchema).decode(await read(key));
  const rec = async (key: Address) =>
    v.getExecutionRecordDecoder().decode(await read(key));
  const root = async (key: Address) =>
    getV03MarginDecoder(clearingSchema).decode(await read(key));
  const scale = quoteUnits.perAtom,
    t = scale / 10n;
  const cases = [];
  for (const id of [10, 11]) {
    const f = await createCounterpartyFixture(c, id, undefined, {
      lots: 4n,
      depth: 16n,
      collateral: 20n,
      balances: [1000n, 1000n, 1000n],
    });
    const { maker, send, B, settlement } = f;
    const { market, marketState, risk, layout } = f.input(B);
    const out = await fundReceiver(
      c,
      f,
      2 * id + 68,
      c.owner,
      c.wallet,
      4n,
      160n,
      0n,
    );
    const page = {
      market: id,
      side: "long" as const,
      shard: maker.shard,
      index: 0n,
    };
    const pageKey = await riskPageAddress(page);
    if (!(await c.h.read(pageKey))) {
      for (const node of await riskDirectoryPath(page))
        if (await c.h.read(node.address)) c.dirs.add(node.address);
      await c.prepare(page);
    }
    const carry = await k(
      "trader_residual",
      e(domain),
      e(maker.signer.address),
      zero,
    );
    const ownerUnits = async () =>
      v.getTraderResidualBalanceDecoder().decode(await read(carry)).units;
    const budget = v.getExposureBudgetDecoder().decode(await read(out.budget));
    const setup: import("@solana/kit").Instruction[] = [
      v.getConfigureExposureBudgetInstruction({
        governance,
        protocol,
        market,
        budget: out.budget,
        expectedRevision: budget.riskRevision,
        maximum: budget.maximum,
        makerStressBps: 0,
      }),
      v.getPreparePositionRecordInstruction({
        payer,
        layout,
        margin: out.receiver,
        position: out.receiverPosition,
        record: out.receiverRecord,
      }),
    ];
    if (!(await c.h.read(carry)))
      setup.push(
        v.getPrepareTraderResidualInstruction({
          payer,
          domain,
          margin: maker.margin,
          residual: carry,
        }),
      );
    await send("prepare maker and exclusive takeover receiver", setup, [
      governance,
    ]);
    const startingCarry = await ownerUnits(),
      startingRoot = (await root(maker.margin)).cash;
    const insurance = await k("ins", num(id)),
      insuranceAuthority = await k("ins_auth", num(id));
    const insuranceVault = await k("ins_vault", num(id), e(mint)),
      journal = await k("ins_journal", e(domain), num(id), zero);
    const insured = id === 11;
    if (insured)
      await send(
        "authorize one funded insurance atom",
        [
          v.getInitializeInsuranceJournalInstruction({
            governance,
            protocol,
            domain,
            market,
            insurance,
            journal,
            limit: 1n,
          }),
        ],
        [governance],
      );
    const fund = async () =>
      v.getInsuranceJournalDecoder().decode(await read(journal));
    const pool = async () =>
      v.getSettlementShardDecoder().decode(await read(settlement));
    const current = async () =>
      getV03MarketRiskEntryDecoder(clearingSchema).decode(await read(risk));
    const mark = async (tenths: bigint) => {
      const s = oracle.getLocalMarkDecoder().decode(await read(f.feed));
      await send(
        "publish maker distress mark " + tenths,
        [
          oracle.getPublishInstruction({
            authority: f.reporter,
            feed: f.feed,
            expected: s.sequence,
            price: tenths * 100_000n,
            confidence: 0n,
          }),
        ],
        [f.reporter],
      );
      await send("authenticate maker distress mark " + tenths, [
        v.getRefreshRiskSnapshotInstruction({
          domain,
          market,
          marketState,
          risk,
          feed: f.feed,
        }),
      ]);
    };
    const take = async (useInsurance = false) => {
      const p = await ip(maker.position);
      const fields = {
        payer,
        domain,
        market,
        marketState,
        risk,
        layout,
        margin: maker.margin,
        position: maker.position,
        record: maker.record,
        ...out,
        ledger,
        vault,
        closure: await individualClosure(c, maker.position, p.core.generation),
        generation: p.core.generation,
        traderSequence: (await rec(maker.record)).sequence,
        receiverSequence: (await rec(out.receiverRecord)).sequence,
        policyRevision: (await current()).riskPolicyVersion,
      };
      const ix = useInsurance
        ? v.getLiquidateCommittedLaneInsuredInstruction({
            ...fields,
            insurance,
            insuranceAuthority,
            insuranceVault,
            journal,
            mint,
            vaultAuthority: c.vaultAuthority,
          })
        : v.getLiquidateCommittedLaneInstruction(fields);
      return {
        ...ix,
        accounts: [
          ...ix.accounts,
          { address: maker.lane, role: AccountRole.READONLY },
          ...takeoverPages(settlement, [pageKey, out.destKey]),
        ],
      };
    };
    const positions = [
      ...f.actors.map((a) => a.position),
      maker.position,
      out.receiverPosition,
    ];
    const roots = [
      ...f.actors.map((a) => a.margin),
      maker.margin,
      out.receiver,
    ];
    const sum = (a: bigint[]) => a.reduce((a, b) => a + b, 0n);
    const whole = async () =>
      sum((await Promise.all(positions.map(ip))).map((p) => p.cash)) +
      sum((await Promise.all(roots.map(root))).map((p) => p.cash));
    const counters = clearingSchema === 7 ? await marketFeeCounters(market) : [];
    const pending = async () => sum(await Promise.all(counters.map(async key =>
      getFeeCounterDecoder().decode(await read(key)).pendingAtoms)));
    const initialPending = await pending();
    let charged = 0n;
    const opening = await f.cl(),
      startingActive = await whole(),
      startVault = await c.token(vault);
    const check = async () => {
      const rows = await Promise.all(positions.map(ip)),
        bank = await f.cl(),
        entry = await current(),
        sb = await pool(),
        j = insured ? await fund() : undefined;
      const price = entry.price * quoteUnits.perPriceSubatom;
      assert.equal(sum(rows.map((p) => p.core.q)), 0n);
      const claims = sum(
        rows.map(
          (p) =>
            p.core.q * price -
            p.core.basis +
            p.core.trading +
            p.core.funding +
            p.core.checkpoint -
            p.core.q * entry.fundingIndex,
        ),
      );
      const external =
        (1n - (await c.token(insuranceVault))) * scale -
        (j?.writtenOffUnits ?? 0n);
      assert.equal(claims + external, sb.poolSubatoms + (j?.refundUnits ?? 0n));
      // Schema 7 keeps unposted fees in active funding. Reconcile that
      // allocation separately from participant balances and posted fees.
      const unposted = (await pending()) - initialPending;
      assert.equal(unposted + bank.feeAtoms - opening.feeAtoms, charged);
      assert.equal(
        (await whole()) - startingActive + unposted,
        bank.activeAtoms - opening.activeAtoms,
      );
      assert.equal(
        (bank.settlementAtoms - opening.settlementAtoms) * scale,
        sb.poolSubatoms +
          sb.dustSubatoms +
          sum(rows.map((p) => p.fundedRemainder)) +
          (await ownerUnits()) -
          startingCarry +
          (j?.refundUnits ?? 0n),
      );
      assert.equal(
        (await c.token(vault)) - startVault,
        bank.activeAtoms -
          opening.activeAtoms +
          bank.feeAtoms -
          opening.feeAtoms +
          bank.settlementAtoms -
          opening.settlementAtoms,
      );
      assert.equal(
        (await c.token(vault)) - startVault,
        1n - (await c.token(insuranceVault)),
      );
    };
    const sell = async (price: bigint) => {
      const ix = await f.makeOrder(B, false, price, price - 1n, 1n, "long");
      await send("maker buys at " + price, [ix], [B.signer]);
      charged += 1n;
      await check();
    };
    await f.reprice(200n);
    await sell(200n);
    const retire = v.getRetireMakerLaneInstruction({
      owner: maker.signer,
      registration: maker.registration,
      margin: maker.margin,
      position: maker.position,
      lane: maker.lane,
      budget: out.budget,
    });
    await send(
      "live maker cannot release exclusive capital",
      [retire],
      [maker.signer],
      6012,
    );
    await mark(1856n);
    const oldLane = await read(maker.lane);
    const first = await take();
    await send("solvent maker retains its own five and six tenths", [first]);
    await check();
    assert.deepEqual(
      [
        (await ip(maker.position)).cash,
        (await ip(maker.position)).fundedRemainder,
        (await root(maker.margin)).cash,
        await ownerUnits(),
        (await ip(out.receiverPosition)).core.q,
      ],
      [5n, 6n * t, startingRoot, startingCarry, 1n],
    );
    assert.deepEqual(await read(maker.lane), oldLane);
    if (!insured) {
      const ix = {
        ...retire,
        accounts: [
          ...retire.accounts,
          { address: carry, role: AccountRole.WRITABLE },
        ],
      };
      await send(
        "flat ordinary maker retires and releases its fraction",
        [ix],
        [maker.signer],
      );
      await check();
      assert.deepEqual(
        [
          (await ip(maker.position)).closed,
          (await ip(maker.position)).fundedRemainder,
          (await root(maker.margin)).cash,
          await ownerUnits(),
        ],
        [1, 0n, startingRoot + 5n, 6n * t],
      );
    } else {
      assert.equal(startingCarry, 6n * t);
      await f.reprice(50n);
      await mark(496n);
      await sell(50n);
      const after = await ip(maker.position);
      assert.deepEqual(
        [after.cash, after.fundedRemainder, after.core.q, after.core.basis],
        [5n, 6n * t, 1n, 50n * scale],
      );
      await mark(440n);
      const ordinary = await take();
      await send("maker deficit needs actual coverage", [ordinary], [], 6037);
      await check();
      const ix = await take(true);
      await send("maker uses five and six tenths before insured gap", [ix]);
      await check();
      const zeroed = await ip(maker.position),
        j = await fund();
      assert.deepEqual(
        [
          zeroed.cash,
          zeroed.fundedRemainder,
          zeroed.core.q,
          (await ip(out.receiverPosition)).core.q,
          j.grossDrawn,
          j.writtenOffUnits,
          j.refundUnits,
          await ownerUnits(),
          (await pool()).poolSubatoms,
        ],
        [0n, 0n, 0n, 2n, 1n, 4n * t, 6n * t, 6n * t, 204n * t],
      );
    }
    cases.push({
      id,
      position: maker.position,
      receiver: out.receiverPosition,
      carry,
      owner: maker.signer.address,
      insuranceVault,
    });
  }
  await c.main.flush();
  writeFileSync(
    c.dir + "/summary.json",
    c.serialized({ stats: c.main.checks, cases, scale, domain, vault }),
  );
}
