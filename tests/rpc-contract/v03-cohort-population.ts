import { getV03MarginDecoder, getV03MarketRiskEntryDecoder } from "@rivalt/sdk/v03-preparation";
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import * as v from "@rivalt/sdk/v03";
import {
  getV03IsolatedDecoder,
  riskPageAddress,
  riskDirectoryPath,
  type RiskPage,
} from "@rivalt/sdk/v03-preparation";
import { fixtureKey } from "./harness.js";
import { createCounterpartyFixture } from "./v03-counterparty-rpc.js";
import { fundReceiver, traderEntitlement } from "./v03-takeover-fixture.js";
import { clearingSchema, quoteUnits } from "./v03-profile.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

const integer64 = (n: bigint) => {
  const b = Buffer.alloc(8);
  b.writeBigUInt64LE(n);
  return b;
};
export async function verifyCohortPopulation(c: SettlementHarness) {
  const {
    payer,
    domain,
    ledger,
    mint,
    vault,
    vaultAuthority,
    governance,
    protocol,
    read,
    k,
    num,
    e,
    zero,
  } = c;
  const results = [],
    scale = quoteUnits.perAtom,
    sizes = [1, 10, 100];
  for (const [index, n] of sizes.entries()) {
    const id = 13 + index,
      quantity = 100n / BigInt(n),
      fee = (quantity * 120n * 2n + 9999n) / 10000n;
    const f = await createCounterpartyFixture(c, id, undefined, {
      lots: 101n,
      depth: 300n,
      collateral: 1600n,
      balances: [21n, 42n, 21n],
      shards: 1,
      tickWidth: 4_000_000n,
    });
    const { market, marketState, risk, layout } = f.input(f.A);
    const lane = await fundReceiver(
      c,
      f,
      140 + 2 * index,
      c.owner,
      c.wallet,
      100n,
      1500n,
      0n,
    );
    const insurance = await k("ins", num(id)),
      insuranceAuthority = await k("ins_auth", num(id));
    const insuranceVault = await k("ins_vault", num(id), e(mint)),
      journal = await k("ins_journal", e(domain), num(id), zero);
    const funds = {
      domain,
      market,
      insurance,
      insuranceAuthority,
      insuranceVault,
      mint,
      ledger,
      vaultAuthority,
      vault,
      settlement: f.settlement,
      journal,
    };
    await f.send(
      "prepare population receiver and insurance",
      [
        v.getPreparePositionRecordInstruction({
          payer,
          layout,
          margin: lane.receiver,
          position: lane.receiverPosition,
          record: lane.receiverRecord,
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
    await f.reprice(120n);
    const source: RiskPage = { market: id, side: "long", shard: 0, index: 0n };
    const sourcePage = await riskPageAddress(source);
    const short = (q: bigint): RiskPage => ({
      market: id,
      side: "short",
      shard: 0,
      index: (120n * q + 1600n) / (256n * q),
    });
    const prepared = new Set<string>();
    const ensure = async (page: RiskPage) => {
      const addr = await riskPageAddress(page);
      if (!prepared.has(addr) && !(await c.h.read(addr))) {
        for (const node of await riskDirectoryPath(page))
          if (await c.h.read(node.address)) c.dirs.add(node.address);
        await c.prepare(page);
      }
      prepared.add(addr);
    };
    const members = [];
    for (let i = 0; i < n; i++) {
      if (i > 0 && i % 20 === 0) await f.reprice(120n);
      const signer = await fixtureKey("v03-E06-" + id + "-owner-" + i),
        wallet = await fixtureKey("v03-E06-" + id + "-wallet-" + i);
      const margin = await c.root(signer.address, 33),
        position = await k("iso", e(margin), num(id), zero),
        record = await c.rec(position);
      const who = {
        name: String(i),
        signer,
        wallet,
        margin,
        position,
        record,
        shard: 0,
        amount: 20n * quantity + fee,
      };
      await f.provision(who);
      const residual = await traderEntitlement(c, who);
      await f.send("prepare member entitlement " + i, [
        v.getPrepareTraderResidualInstruction({
          payer,
          domain,
          margin,
          residual,
        }),
      ]);
      const previous = quantity * BigInt(i),
        dest = short(previous + quantity);
      const pages = [source, dest];
      if (previous && short(previous).index !== dest.index)
        pages.push(short(previous));
      for (const page of pages) await ensure(page);
      const buy = await c.order(
        true,
        quantity,
        120n * quantity + fee,
        [quantity],
        false,
        pages,
        {
          nominees: [f.maker],
          traderSigner: signer,
          marketId: id,
          isolatedMargin: margin,
          isolatedPosition: position,
          fee,
        },
      );
      if (i === 0) await c.prepareTable(buy);
      await f.send("open independently funded member " + i, [buy], [signer]);
      members.push({ ...who, residual });
    }
    const rec = (addr: Address) =>
      read(addr).then((b) => v.getExecutionRecordDecoder().decode(b));
    const ip = (addr: Address) =>
      read(addr).then((b) => getV03IsolatedDecoder(clearingSchema).decode(b));
    const indexed = await rec(members[0].record);
    assert.deepEqual(
      [indexed.pageId, indexed.offset, indexed.shard],
      [0n, 25, 0],
    );
    const origin = {
      sourcePage,
      side: 0,
      pageId: 0n,
      offset: indexed.offset,
      riskShard: 0,
      incarnation: indexed.incarnation,
      generation: indexed.cohortGeneration,
    };
    const receipt = await k(
      "receipt",
      e(domain),
      e(sourcePage),
      Uint8Array.of(origin.offset),
      integer64(origin.incarnation),
      integer64(origin.generation),
    );
    const progress = await k("receipt_settle", e(receipt));
    const feeBefore = (await f.cl()).feeAtoms,
      vaultBefore = await c.token(vault);
    const membersBefore = await Promise.all(
      members.map((m) => read(m.position)),
    );
    await f.refresh(104n);
    const ix = v.getLiquidateCohortInstruction({
      ...funds,
      ...lane,
      payer,
      marketState,
      risk,
      layout,
      origin,
      receipt,
      progress,
      policyRevision: getV03MarketRiskEntryDecoder(clearingSchema).decode(await read(risk))
        .riskPolicyVersion,
      receiverSequence: (await rec(lane.receiverRecord)).sequence,
    });
    const commit: Instruction = {
      ...ix,
      accounts: [
        ...ix.accounts,
        ...[...new Set([sourcePage, lane.destKey])].map((address) => ({
          address,
          role: AccountRole.WRITABLE,
        })),
      ],
    };
    for (const m of members)
      assert(
        !commit.accounts!.some((a) =>
          [m.margin, m.position, m.record].includes(a.address),
        ),
      );
    await c.prepareTable(commit);
    if (n === 1) {
      const trader = members[0];
      const reduction = await c.order(
        false,
        quantity,
        quantity * 120n - fee,
        [quantity],
        false,
        [source, short(100n)],
        {
          nominees: [f.maker],
          traderSigner: trader.signer,
          marketId: id,
          isolatedMargin: trader.margin,
          isolatedPosition: trader.position,
          fee,
        },
      );
      await c.prepareTable({
        ...commit,
        accounts: [...commit.accounts!, ...reduction.accounts!],
      });
      const label = "signed reduction reaches retired generation";
      await c.submitAcrossTransition(
        "portfolio individual " + label,
        () => f.send("population commit " + n, [commit]),
        () => f.send(label, [reduction], [trader.signer], 6023),
        6023,
      );
    } else await f.send("population commit " + n, [commit]);
    assert.deepEqual(
      await Promise.all(members.map((m) => read(m.position))),
      membersBefore,
    );
    const r = v.getLiquidationReceiptDecoder().decode(await read(receipt));
    assert.deepEqual(
      [
        r.cell.members,
        r.cell.q,
        r.activeAtoms,
        r.equity,
        r.claimBound,
        r.drawAtoms,
      ],
      [n, 100n, 2000n, 400n * scale, 400n * scale, 0n],
    );
    assert.deepEqual(
      [
        (await ip(lane.receiverPosition)).core.q,
        (await ip(f.maker.position)).core.q,
      ],
      [100n, -100n],
    );
    await f.reprice(120n);
    const fresh = await f.makeOrder(f.C, true, 120n, 121n, 1n);
    await c.prepareTable(fresh);
    await f.send(
      "reuse retired cell before historical payments " + n,
      [fresh],
      [f.C.signer],
    );
    const next = await rec(f.C.record);
    assert(next.cohortGeneration > origin.generation);
    assert.equal(next.offset, origin.offset);
    const order = [...members];
    let seed = 137 + n;
    for (let i = n - 1; i > 0; i--) {
      seed = (1664525 * seed + 1013904223) >>> 0;
      const j = seed % (i + 1);
      [order[i], order[j]] = [order[j], order[i]];
    }
    for (const m of order) {
      const pay = v.getMaterializeReceiptInstruction({
        domain,
        market,
        ledger,
        margin: m.margin,
        position: m.position,
        record: m.record,
        receipt,
        progress,
      });
      await f.send("historical member payment " + n + "/" + m.name, [
        {
          ...pay,
          accounts: [
            ...pay.accounts,
            { address: m.residual, role: AccountRole.WRITABLE },
          ],
        },
      ]);
      assert.equal(
        getV03MarginDecoder(clearingSchema).decode(await read(m.margin)).cash,
        4n * quantity,
      );
      assert.equal((await ip(m.position)).core.q, 0n);
    }
    await f.send("finalize population " + n, [
      v.getFinalizeReceiptInstruction({ ...funds, receipt, progress }),
    ]);
    assert.equal(
      (await rec(f.C.record)).cohortGeneration,
      next.cohortGeneration,
    );
    assert.deepEqual(
      [
        (await ip(f.C.position)).core.q,
        (await ip(lane.receiverPosition)).core.q,
        (await ip(f.maker.position)).core.q,
      ],
      [1n, 100n, -101n],
    );
    const p = v.getLiquidationSettlementDecoder().decode(await read(progress));
    assert.deepEqual(
      [p.remaining, p.paidUnits, p.finalized, p.writtenOffUnits],
      [0, 400n * scale, true, 0n],
    );
    assert.equal(
      v.getSettlementShardDecoder().decode(await read(f.settlement))
        .poolSubatoms,
      1600n * scale,
    );
    assert.equal(await c.token(vault), vaultBefore);
    assert.equal((await f.cl()).feeAtoms - feeBefore, 1n);
    await c.main.flush();
    const measurements = (i: number) => {
      const load = (name: string) =>
        JSON.parse(
          readFileSync(c.dir + "/" + name + "-" + i + ".json", "utf8"),
        );
      const t = load("transaction"),
        msg = t.transaction.message,
        w = t.meta.loadedAddresses?.writable ?? [];
      assert.equal(t.meta.err, null);
      assert.equal(t.transaction.signatures[0], c.main.checks[i].signature);
      return {
        cu: t.meta.computeUnitsConsumed,
        bytes: c.main.checks[i].bytes,
        accounts:
          msg.accountKeys.length +
          w.length +
          (t.meta.loadedAddresses?.readonly ?? []).length,
        writable:
          msg.accountKeys.length -
          msg.header.numReadonlySignedAccounts -
          msg.header.numReadonlyUnsignedAccounts +
          w.length,
        loaded: load("simulation").value.loadedAccountsDataSize,
      };
    };
    const commitIndex = c.main.checks.findIndex((x) =>
      String(x.label).endsWith("population commit " + n),
    );
    const pays = c.main.checks.flatMap((check, i) =>
      String(check.label).includes("historical member payment " + n + "/")
        ? [measurements(i)]
        : [],
    );
    assert.equal(pays.length, n);
    results.push({
      members: n,
      quantity: 100,
      commit: measurements(commitIndex),
      materializations: n,
      materializationCu: pays.reduce((s, x) => s + x.cu, 0),
      receiptBytes: (await read(receipt)).length,
      settlementBytes: (await read(progress)).length,
      receiptRent: String(await c.h.rent((await read(receipt)).length)),
      settlementRent: String(await c.h.rent((await read(progress)).length)),
    });
    writeFileSync(
      c.dir + "/summary.json",
      c.serialized({ results, stats: c.main.checks }),
    );
  }
  assert.equal(new Set(results.map((r) => r.commit.accounts)).size, 1);
  assert.equal(new Set(results.map((r) => r.commit.writable)).size, 1);
}
