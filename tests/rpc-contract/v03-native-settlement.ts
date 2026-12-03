/** Signed settlements competing with default detection on Agave's transaction scheduler. */
import assert from "node:assert/strict";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import type { Keypair } from "@solana/web3.js";
import { getMintToInstruction } from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import * as m from "@rivalt/sdk/v03-maker";
import * as oracle from "@rivalt/sdk/v03-test-oracle";
import { buildV03ProfitPayment } from "@rivalt/sdk/v03-execution";
import {
  getV03MarginDecoder,
  getV03IsolatedDecoder,
  getV03MarketRiskEntryDecoder,
  isolatedPositionShard,
  riskPageAddress,
  type RiskPage,
} from "@rivalt/sdk/v03-preparation";
import { fixtureKey } from "./harness.js";
import { clearingSchema, quoteUnits } from "./v03-profile.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";

export async function measureNativeSettlement(
  c: SettlementHarness,
  mode: string,
) {
  assert(["payments", "gate"].includes(mode));
  const {
    h,
    read,
    k,
    num,
    e,
    zero,
    domain,
    ledger,
    layout,
    risk,
    marketState,
    payer,
    owner,
    mint,
    wallet,
    makers,
    dir,
    serialized,
  } = c;
  const market = await k("market", num(0)),
    settlement = await k("settle", num(0), zero);
  const unit = quoteUnits.perAtom,
    provider = makers[0];
  const curvePages: RiskPage[] = [
    { market: 0, shard: provider.shard, side: "long", index: -1n },
    { market: 0, shard: provider.shard, side: "short", index: 0n },
  ];
  const trader = async (
    signer: Keypair,
    source: Address,
    id: number,
    amount: bigint,
    isolated = false,
  ) => {
    const margin = await c.root(signer.address, id),
      position = await k("iso", e(margin), num(0), zero),
      record = await c.rec(isolated ? position : margin);
    const setup: Instruction[] = [
      getMintToInstruction({
        mint,
        token: source,
        mintAuthority: payer,
        amount,
      }),
      v.getCreateMarginInstruction({
        owner: signer,
        domain,
        margin,
        id,
        mode: isolated ? 0 : 1,
      }),
      c.moveDeposit(signer, source, margin, amount),
    ];
    if (isolated)
      setup.push(
        v.getCreateIsolatedPositionInstruction({
          owner: signer,
          margin,
          market,
          position,
          subId: 0,
        }),
        v.getMoveIsolatedCashInstruction({
          owner: signer,
          margin,
          position,
          amount,
          toPosition: true,
        }),
        v.getPreparePositionRecordInstruction({
          payer,
          margin,
          position,
          layout,
          record,
        }),
      );
    else
      setup.push(v.getPrepareCrossRecordInstruction({ payer, margin, record }));
    await h.send("portfolio native fund " + id, setup, [signer]);
    return { signer, margin, position, record, isolated };
  };
  const a = await trader(owner, wallet, 71, 101n);
  const b = await trader(makers[1].signer, makers[1].source.address, 72, 101n);
  const debtor = await trader(
    makers[2].signer,
    makers[2].source.address,
    73,
    81n,
    true,
  );
  const short: RiskPage = {
    market: 0,
    shard: await isolatedPositionShard(debtor.position, 0, v.getRiskLayoutDecoder().decode(await read(layout)).shards, clearingSchema),
    side: "short",
    index: 0n,
  };
  for (const page of [...curvePages, short])
    if (!(await h.read(await riskPageAddress(page)))) await c.prepare(page);
  const reporter = await fixtureKey("timed-mark-reporter");
  const feed = await c.pda(
    oracle.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS,
    "mark",
    e(reporter.address),
    num(0),
  );
  async function mark(price: bigint) {
    const prior = oracle.getLocalMarkDecoder().decode(await read(feed));
    await h.send(
      "portfolio native mark " + price,
      [
        oracle.getPublishInstruction({
          authority: reporter,
          feed,
          expected: prior.sequence,
          price: price * 1000000n,
          confidence: 0n,
        }),
      ],
      [reporter],
    );
    await h.send("portfolio native authenticate " + price, [
      v.getRefreshRiskSnapshotInstruction({
        domain,
        market,
        marketState,
        risk,
        feed,
      }),
    ]);
  }
  async function quote(price: bigint) {
    const prior = m.getPriceDecoder().decode(await read(provider.price));
    await h.send(
      "portfolio native reprice " + price,
      [c.publish(provider, prior.sequence, price)],
      [provider.signer],
    );
  }
  async function fill(t: typeof a, buy: boolean, price: bigint) {
    const ix = await c.order(
      buy,
      1n,
      price + (buy ? 1n : -1n),
      [1n],
      !t.isolated,
      t.isolated ? [...curvePages, short] : curvePages,
      {
        nominees: [provider],
        traderSigner: t.signer,
        crossMargin: t.margin,
        isolatedMargin: t.margin,
        isolatedPosition: t.position,
      },
    );
    await c.prepareTable(ix);
    await h.send("portfolio native matched fill " + t.margin, [ix], [t.signer]);
  }
  await mark(100n);
  await quote(100n);
  await fill(a, true, 100n);
  await fill(b, true, 100n);
  await fill(debtor, false, 100n);
  await mark(150n);
  await quote(150n);
  await fill(a, false, 150n);
  await fill(b, false, 150n);
  const page = await riskPageAddress(short);
  const bind = { domain, market, marketState, risk, layout, ledger };
  const ip = async () =>
    getV03IsolatedDecoder(clearingSchema).decode(await read(debtor.position));
  const ma = async (t: typeof a) =>
    getV03MarginDecoder(clearingSchema).decode(await read(t.margin));
  const pool = async () =>
    v.getSettlementShardDecoder().decode(await read(settlement));
  const cash = async () => v.getCashLedgerDecoder().decode(await read(ledger));
  await mark(180n);
  const collect = v.getCollectLossInstruction({
    ...bind,
    signer: payer,
    margin: debtor.margin,
    record: debtor.record,
  });
  await h.send("portfolio native collect 80 actual atoms", [
    {
      ...collect,
      accounts: [
        ...collect.accounts,
        ...[debtor.position, page, settlement].map((address) => ({
          address,
          role: AccountRole.WRITABLE,
        })),
      ],
    },
  ]);
  assert.equal((await ip()).cash, 0n);
  assert.equal((await pool()).poolSubatoms, 80n * unit);
  for (const t of [a, b]) {
    const p = await ma(t);
    assert.deepEqual(
      [p.cash, p.slots[0].q, p.slots[0].trading],
      [99n, 0n, 50n * unit],
    );
  }
  await mark(181n);
  const priorPolicy = getV03MarketRiskEntryDecoder(clearingSchema).decode(await read(risk));
  assert.equal(priorPolicy.settlementStatus, 0);
  const epoch = Buffer.alloc(8);
  epoch.writeBigUInt64LE(1n);
  const evidence = await k("default_case", e(domain), num(0), epoch);
  const openGate = v.getRecordDefaultPendingInstruction({
    ...bind,
    payer,
    margin: debtor.margin,
    position: debtor.position,
    record: debtor.record,
    evidence,
    epoch: 1n,
  });
  const gate: Instruction = {
    ...openGate,
    accounts: [
      ...openGate.accounts,
      { address: page, role: AccountRole.READONLY },
    ],
  };
  const payment = (t: typeof a) =>
    buildV03ProfitPayment(
      {
        ...bind,
        signer: t.signer,
        margin: t.margin,
        record: t.record,
        requested: 50n,
        minimum: 1n,
      },
      { settlement },
    );
  const requested = [
    { label: "A", signer: a.signer, ix: payment(a) },
    { label: "B", signer: b.signer, ix: payment(b) },
  ];
  if (mode === "gate")
    requested.push({ label: "gate", signer: payer, ix: gate });
  const physical = await c.token(c.vault),
    before = await cash();
  const path = dir + "/native-settlement";
  mkdirSync(path);
  let arrivals = 0,
    start = 0,
    release = () => {};
  const barrier = new Promise<void>((resolve) => {
    release = resolve;
  });
  const racing = await openCanonicalRpcHarness(
    process.env.RIVALT_RPC_URL!,
    process.env.RIVALT_WS_URL!,
    path,
    {
      deferFinality: true,
      observeOutcomes: () => true,
      computeUnitLimit: () => 400000,
      payerFor: (label) => requested.find((r) => r.label === label)!.signer,
      afterSimulation: (_label, _sig, error) =>
        assert.equal(
          error,
          null,
          "Every offered settlement must simulate successfully before the gate",
        ),
      beforeBroadcast: async () => {
        if (++arrivals === requested.length) {
          start = performance.now();
          release();
        }
        await barrier;
      },
    },
  );
  try {
    const finish = await Promise.all(
      requested.map(async (r) => {
        try {
          await racing.h.send(r.label, [r.ix]);
          return performance.now();
        } catch (err) {
          release();
          throw err;
        }
      }),
    );
    const elapsedMs = Math.max(...finish) - start;
    await racing.flush();
    const rows = await Promise.all(
      racing.checks.map(async (ch, i) => {
        const tx = JSON.parse(
          readFileSync(path + "/transaction-" + i + ".json", "utf8"),
        );
        const block = await racing.rpc.call("getBlock", [
          tx.slot,
          {
            commitment: "finalized",
            transactionDetails: "signatures",
            rewards: false,
            maxSupportedTransactionVersion: 1,
          },
        ]);
        const index = block.signatures.indexOf(ch.signature);
        assert(index >= 0);
        const msg = tx.transaction.message,
          header = msg.header;
        const writable = msg.accountKeys
          .filter(
            (_: string, j: number) =>
              j <
                header.numRequiredSignatures -
                  header.numReadonlySignedAccounts ||
              (j >= header.numRequiredSignatures &&
                j <
                  msg.accountKeys.length - header.numReadonlyUnsignedAccounts),
          )
          .concat(tx.meta.loadedAddresses.writable);
        const allKeys: string[] = [
          ...msg.accountKeys,
          ...tx.meta.loadedAddresses.writable,
          ...tx.meta.loadedAddresses.readonly,
        ];
        assert(
          allKeys.includes(risk),
          "every contender must load the authoritative market policy",
        );
        return {
          readonly: allKeys.filter((key) => !writable.includes(key)),
          label: String(ch.label),
          signature: String(ch.signature),
          slot: Number(tx.slot),
          index,
          error: tx.meta.err,
          cu: Number(ch.computeUnits),
          bytes: Number(ch.bytes),
          keys: Number(ch.loadedAccounts),
          loaded: JSON.parse(
            readFileSync(path + "/simulation-" + i + ".json", "utf8"),
          ).value.loadedAccountsDataSize,
          writable,
        };
      }),
    );
    rows.sort((x, y) => x.slot - y.slot || x.index - y.index);
    let remaining = 80n,
      gated = false;
    const credited = new Map<string, bigint>();
    for (const row of rows) {
      if (row.label === "gate") {
        assert.equal(row.error, null);
        gated = true;
        assert(row.writable.includes(risk));
        continue;
      }
      assert(row.readonly.includes(risk));
      assert(row.writable.includes(settlement));
      if (gated) {
        assert.equal(row.error?.InstructionError?.[1]?.Custom, 6020);
        credited.set(row.label, 0n);
      } else {
        assert.equal(row.error, null);
        const paid = remaining < 50n ? remaining : 50n;
        remaining -= paid;
        credited.set(row.label, paid);
      }
    }
    if (!gated)
      await h.send("portfolio native commit default after payments", [gate]);
    for (const [name, t] of [
      ["A", a],
      ["B", b],
    ] as const) {
      const pos = await ma(t),
        paid = credited.get(name)!;
      assert.deepEqual(
        [pos.cash, pos.slots[0].trading],
        [99n + paid, (50n - paid) * unit],
      );
    }
    const policy = getV03MarketRiskEntryDecoder(clearingSchema).decode(await read(risk)),
      observed = v.getDefaultCaseDecoder().decode(await read(evidence));
    assert.deepEqual(
      [policy.settlementStatus, policy.riskPolicyVersion, observed.deficit],
      [1, priorPolicy.riskPolicyVersion + 1n, unit],
    );
    const after = await cash();
    assert.deepEqual(
      [
        (await pool()).poolSubatoms,
        after.activeAtoms - before.activeAtoms,
        before.settlementAtoms - after.settlementAtoms,
        await c.token(c.vault),
      ],
      [remaining * unit, 80n - remaining, 80n - remaining, physical],
    );
    await h.send(
      "portfolio native later ordinary payment refuses",
      [payment(a)],
      [a.signer],
      6020,
    );
    const trace: Record<string, { stage: string; worker: string }[]> =
      Object.fromEntries(rows.map((r) => [r.signature, []]));
    for (const line of readFileSync(
      process.env.RIVALT_AGAVE_QUEUE_TRACE!,
      "utf8",
    ).split("\n")) {
      const [, stage, , sig, worker] = line.trim().split(/\s+/);
      trace[sig]?.push({ stage, worker });
    }
    for (const events of Object.values(trace)) {
      for (const stage of ["admitted", "assigned", "worker"])
        assert(
          events.some((e) => e.stage === stage),
          stage,
        );
    }
    const successful = rows.filter((r) => !r.error).length;
    writeFileSync(
      path + "/result.json",
      serialized({
        report: {
          mode,
          offered: rows.length,
          successful,
          elapsedMs,
          confirmedPerSecond: (successful * 1000) / elapsedMs,
          paidA: credited.get("A"),
          paidB: credited.get("B"),
          remaining,
        },
        rows,
        trace,
      }),
    );
  } finally {
    release();
    try {
      await racing.flush();
    } finally {
      racing.ws.close();
    }
  }
}
