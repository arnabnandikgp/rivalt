import { getV03IsolatedDecoder } from "./gpr3-layout.js";
/** Signed isolated-bank test. Every creditor starts on an empty chain. */
import assert from "node:assert/strict";
import { writeFileSync, appendFileSync } from "node:fs";
import {
  AccountRole,
  getBase58Decoder,
  type Instruction,
  type Address,
} from "@solana/kit";
import type { Keypair } from "@solana/web3.js";
import { signCanonicalInstructions } from "@rivalt/sdk";
import {
  getCreateAccountInstruction,
  getTransferSolInstruction,
} from "@solana-program/system";
import {
  getInitializeAccount3Instruction,
  getMintToInstruction,
  TOKEN_PROGRAM_ADDRESS,
} from "@solana-program/token";
import {
  getV03MarginDecoder,
  getV03MarketRiskEntryDecoder,
  type RiskPage,
  isolatedPositionShard,
} from "@rivalt/sdk/v03-preparation";
import * as v from "@rivalt/sdk/v03";
import { withWithdrawalAccounts } from "@rivalt/sdk/v03-execution";
import { getAdjustMakerCapitalInstructionAsync } from "@rivalt/sdk/unified";
import {
  marketFeeCounters,
  buildUnifiedSweep,
} from "@rivalt/sdk/unified-execution";
import { fixtureKey } from "./harness.js";
import { eventually } from "./wire.js";
import { quoteUnits } from "./v03-profile.js";
import { createCounterpartyFixture } from "./v03-counterparty-rpc.js";
import {
  fundReceiver,
  individualClosure,
  traderEntitlement,
  takeoverPages,
} from "./v03-takeover-fixture.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

type Offer = { ixs: Instruction[]; signers: Keypair[]; payer: Keypair };
const save = (data: unknown) =>
  JSON.stringify(data, (_, x) => (typeof x === "bigint" ? String(x) : x));
const unit = quoteUnits.perAtom;
const cohort = process.env.RIVALT_GPR_COHORT === "1";
async function burst(c: SettlementHarness, stage: string, offers: Offer[]) {
  const { rpc } = c.main;
  const block = (
    await rpc.call("getLatestBlockhash", [{ commitment: "confirmed" }])
  ).value;
  const signed = await Promise.all(
    offers.map(async (row) => {
      const { transaction, wireBytes } = await signCanonicalInstructions(
        { getLatestBlockhash: async () => block },
        row.payer,
        row.ixs,
        {
          computeUnitLimit: 900000,
          loadedAccountsDataSizeLimit: 8 * 1024 * 1024,
          heapSize: 256 * 1024,
        },
        row.signers,
      );
      assert.equal(transaction.version, 1);
      return {
        wire: Buffer.from(transaction.serialize()).toString("base64"),
        signature: getBase58Decoder().decode(transaction.signatures[0]),
        bytes: wireBytes,
      };
    }),
  );
  const start = performance.now();
  for (let i = 0; i < signed.length; i += 35) {
    await Promise.all(
      signed.slice(i, i + 35).map(async (tx) => {
        assert.equal(
          await rpc.call("sendTransaction", [
            tx.wire,
            { encoding: "base64", skipPreflight: true, maxRetries: 10 },
          ]),
          tx.signature,
        );
      }),
    );
  }
  const submitted = performance.now() - start;
  const stamps = new Map<string, number>();
  const check = async () => {
    let ready = true;
    for (let i = 0; i < signed.length; i += 200) {
      const part = signed.slice(i, i + 200);
      const found = await rpc.call("getSignatureStatuses", [
        part.map((x) => x.signature),
      ]);
      for (const [j, s] of found.value.entries()) {
        if (!s || s.confirmationStatus === "processed") {
          ready = false;
          continue;
        }
        if (s.err) {
          const tx = await rpc.call("getTransaction", [
            part[j].signature,
            {
              encoding: "json",
              commitment: "confirmed",
              maxSupportedTransactionVersion: 1,
            },
          ]);
          throw Error(stage + " " + save([s.err, tx?.meta?.logMessages]));
        }
        if (!stamps.has(part[j].signature))
          stamps.set(part[j].signature, performance.now() - start);
      }
    }
    return ready;
  };
  await eventually(check, Boolean, stage, 60000);
  const elapsed = performance.now() - start;
  const rows = [];
  for (let i = 0; i < signed.length; i += 25) {
    rows.push(
      ...(await Promise.all(
        signed.slice(i, i + 25).map(async (x) => {
          const tx = await rpc.call("getTransaction", [
            x.signature,
            {
              encoding: "json",
              commitment: "confirmed",
              maxSupportedTransactionVersion: 1,
            },
          ]);
          assert.equal(tx.version, 1);
          assert.equal(tx.meta.err, null);
          const m = tx.transaction.message,
            h = m.header;
          assert.equal(m.addressTableLookups?.length ?? 0, 0);
          return {
            stage,
            signature: x.signature,
            slot: tx.slot,
            cu: tx.meta.computeUnitsConsumed,
            bytes: x.bytes,
            ms: stamps.get(x.signature),
            keys: m.accountKeys.length,
            writable: m.accountKeys.filter(
              (_: string, j: number) =>
                j < h.numRequiredSignatures - h.numReadonlySignedAccounts ||
                (j >= h.numRequiredSignatures &&
                  j < m.accountKeys.length - h.numReadonlyUnsignedAccounts),
            ),
          };
        }),
      )),
    );
  }
  appendFileSync(
    c.dir + "/batches.jsonl",
    save({ stage, submitted, elapsed, rows }) + "\n",
  );
  console.log("confirmed", stage, rows.length, elapsed);
  return rows.map((x) => x.signature);
}

const joint = process.env.RIVALT_GPR_JOINT === "1";
export async function exercise(
  c: SettlementHarness,
  id = 14,
  peer?: () => Promise<void>,
  btc?: () => Promise<void>,
): Promise<void> {
  const pilot = process.env.RIVALT_GPR3 === "pilot";
  const gpr6 = process.env.RIVALT_GPR6;
  const mixed = process.env.RIVALT_GPR7;
  const secondReceiver =
    mixed === "mixed" &&
    (process.env.RIVALT_GPR8 === "funded" ||
      ["funded", "live"].includes(process.env.RIVALT_GPR9 ?? ""));
  const heldHistory = process.env.RIVALT_GPR5 === "history";
  const count = Number(process.env.RIVALT_GPR_N),
    hybrid = process.env.RIVALT_GPR5 === "hybrid",
    n = mixed
      ? BigInt((3 * count) / 4)
      : gpr6
        ? (3n * BigInt(count)) / 2n
        : BigInt(count) * (hybrid ? 2n : 1n);
  assert(n >= 3n && n % 3n === 0n);
  const cutoff = BigInt(process.env.RIVALT_GPR4 ?? 0);
  const fee = (120n * n * 2n + 9999n) / 10000n,
    // The active book pays only one wave of fees. Preserve the same cap
    // and size the borrower against the lesser of that cap and real resources.
    available =
      1n +
      ((mixed
        ? BigInt(count) + 3n
        : gpr6
          ? BigInt(count)
          : hybrid
            ? n / 2n + 2n
            : n) +
        fee) /
        4n,
    partial =
      secondReceiver || (cutoff === 88n && available < n / 3n)
        ? available
        : n / 3n,
    principal = cohort
      ? 45n * n
      : (cutoff === 88n
          ? 16n * n - (mixed ? 8n : hybrid ? 1n : 0n)
          : cutoff === 89n
            ? (31n * n) / 2n
            : 20n * n) - partial;
  const {
    domain,
    ledger,
    mint,
    vault,
    vaultAuthority,
    governance,
    protocol,
    payer,
    k,
    num,
    e,
    zero,
    read,
  } = c;
  if (joint) assert.equal(n, 3n);
  const cross = await c.root(c.owner.address, 22);
  const prior = joint && id === 14;
  const f = await createCounterpartyFixture(c, id, undefined, {
    lots: 2n * n + 10n,
    depth: 5n * n + 20n,
    tickWidth:
      mixed || gpr6
        ? 20_500_000n
        : hybrid
          ? 180000000n
          : cutoff
            ? cutoff !== 88n && n <= 150n
              ? 150000000n
              : undefined
            : prior
              ? 3000000n
              : cohort
                ? 4000000n
                : undefined,
    collateral: prior ? 50n : 60n * n,
    balances: [
      principal + fee,
      hybrid ? 146n : cutoff ? 60n * n : prior ? 21n : 42n,
      mixed ? 42n : hybrid ? 57n : cutoff ? 20n * n + fee : 42n,
    ],
    shards: mixed || hybrid || gpr6 ? 2 : 1,
  });
  const { A, maker, settlement, send } = f;
  const { market, marketState, risk, layout } = f.input(A);
  const base = await f.cl();
  const custody = await c.token(vault);
  const initial = await getV03IsolatedDecoder(7).decode(await read(A.position));
  assert.equal(initial.cash, principal + fee);
  const lane = await fundReceiver(
    c,
    f,
    id === 14 ? 250 : 252,
    c.owner,
    c.wallet,
    n,
    30n * n,
    0n,
  );
  const residual = await traderEntitlement(c, A);
  const insurance = await k("ins", num(id)),
    insuranceAuthority = await k("ins_auth", num(id)),
    insuranceVault = await k("ins_vault", num(id), e(mint)),
    journal = await k("ins_journal", e(domain), num(id), zero),
    fees = await k("fee", num(id), zero);
  const funds = {
    domain,
    market,
    mint,
    vault,
    vaultAuthority,
    ledger,
    fees,
    insurance,
    insuranceVault,
    insuranceAuthority,
  };
  await send(
    "prepare receiver and draw cap",
    [
      v.getPreparePositionRecordInstruction({
        payer,
        layout,
        margin: lane.receiver,
        position: lane.receiverPosition,
        record: lane.receiverRecord,
      }),
      v.getPrepareTraderResidualInstruction({
        payer,
        domain,
        margin: A.margin,
        residual,
      }),
      v.getInitializeInsuranceJournalInstruction({
        governance,
        protocol,
        domain,
        market,
        insurance,
        journal,
        limit: secondReceiver ? available + 13n * n + 34n : n / 3n,
      }),
    ],
    [governance],
  );
  const historical = prior
    ? await freezeOld(c, f, { ...funds, journal, settlement })
    : undefined;
  const users = await Promise.all(
    Array.from({ length: count }, async (_, i) => {
      const trial = process.env.RIVALT_GPR12 ?? "";
      const signerIndex =
        ["shared", "pair"].includes(trial) && i === count - 1 ? i - 1 : i;
      const extra =
        i >= 1 &&
        i <=
          (trial === "many"
            ? 6
            : ["cash", "mixed", "pair"].includes(trial)
              ? 1
              : 0);
      const signer = await fixtureKey("gpr3-trader-" + id + "-" + signerIndex),
        wallet = await fixtureKey("gpr3-wallet-" + id + "-" + i);
      const rootId =
        (process.env.RIVALT_GPR11 === "other" ||
          ["root", "shared", "mixed", "pair"].includes(trial)) &&
        i === count - 1
          ? 34
          : 33;
      const margin = await c.root(signer.address, rootId),
        position = await k("iso", e(margin), num(id), zero);
      return {
        signer,
        wallet,
        margin,
        position,
        rootId,
        record: await c.rec(position),
        amount: mixed
          ? BigInt(i) < n
            ? extra
              ? 57n
              : 56n
            : 24n
          : gpr6 && i % 2
            ? 83n
            : cohort
              ? 21n
              : 42n,
        name: String(i),
        shard:
          mixed || hybrid || gpr6
            ? await isolatedPositionShard(position, id, 2, 7)
            : 0,
        residual: await k(
          "trader_residual",
          e(domain),
          e(signer.address),
          zero,
        ),
      };
    }),
  );
  const rent = await c.h.rent(165);
  const signatures: string[] = [];
  const batch = async (stage: string, offers: Offer[]) =>
    signatures.push(...(await burst(c, stage, offers)));
  for (let i = 0; i < count; i += 150) {
    await batch(
      "fund",
      users
        .slice(i, i + 150)
        .map(
          ({
            signer: owner,
            rootId,
            wallet,
            margin,
            position,
            amount,
            record,
            residual,
          }) => ({
            payer,
            signers: [owner, wallet],
            ixs: [
              getTransferSolInstruction({
                source: payer,
                destination: owner.address,
                amount: 50000000n,
              }),
              getCreateAccountInstruction({
                payer,
                newAccount: wallet,
                lamports: rent,
                space: 165n,
                programAddress: TOKEN_PROGRAM_ADDRESS,
              }),
              getInitializeAccount3Instruction({
                account: wallet.address,
                mint,
                owner: owner.address,
              }),
              getMintToInstruction({
                mint,
                token: wallet.address,
                mintAuthority: payer,
                amount,
              }),
              v.getCreateMarginInstruction({
                owner,
                domain,
                margin,
                id: rootId,
                mode: 0,
              }),
              v.getCreateIsolatedPositionInstruction({
                owner,
                margin,
                market,
                position,
                subId: 0,
              }),
              c.moveDeposit(owner, wallet.address, margin, amount),
              v.getMoveIsolatedCashInstruction({
                owner,
                margin,
                position,
                amount,
                toPosition: true,
              }),
              v.getPreparePositionRecordInstruction({
                payer,
                layout,
                margin,
                position,
                record,
              }),
              ...(cohort || secondReceiver
                ? [
                    v.getPrepareTraderResidualInstruction({
                      payer,
                      domain,
                      margin,
                      residual,
                    }),
                  ]
                : []),
            ],
          }),
        ),
    );
  }
  await f.reprice(120n);
  await send(
    "borrower long",
    [await f.makeOrder(A, true, 120n, 120n * n + fee, n)],
    [A.signer],
  );
  const page: RiskPage = { market: id, side: "short", shard: 0, index: 0n };
  if (cohort) {
    assert(!joint);
    const offers: Offer[] = [];
    for (let i = 0; i < count; i += 20)
      offers.push(
        ...(await Promise.all(
          users.slice(i, i + 20).map(async (u) => ({
            payer: u.signer,
            signers: [],
            ixs: [
              await c.order(
                true,
                1n,
                121n,
                [1n],
                false,
                [page, { ...page, side: "long" }],
                {
                  nominees: [maker],
                  traderSigner: u.signer,
                  marketId: id,
                  isolatedMargin: u.margin,
                  isolatedPosition: u.position,
                  fee: 1n,
                },
              ),
            ],
          })),
        )),
      );
    await f.reprice(120n);
    await batch("long", offers);
    const rec = async (address: Address) =>
      v.getExecutionRecordDecoder().decode(await read(address));
    const old = await rec(users[0].record);
    assert.equal(old.offset, 25);
    const sourcePage = f.keys[0];
    const origin = {
      sourcePage,
      side: 0,
      pageId: 0n,
      offset: old.offset,
      riskShard: 0,
      incarnation: old.incarnation,
      generation: old.cohortGeneration,
    };
    const u64 = (x: bigint) => {
      const b = Buffer.alloc(8);
      b.writeBigUInt64LE(x);
      return b;
    };
    const receipt = await k(
      "receipt",
      e(domain),
      e(sourcePage),
      Uint8Array.of(origin.offset),
      u64(origin.incarnation),
      u64(origin.generation),
    );
    const progress = await k("receipt_settle", e(receipt));
    const funding = { ...funds, journal, settlement };
    const close = v.getLiquidateCohortInstruction({
      ...funding,
      ...lane,
      payer,
      marketState,
      risk,
      layout,
      origin,
      receipt,
      progress,
      policyRevision: getV03MarketRiskEntryDecoder(7).decode(await read(risk))
        .riskPolicyVersion,
      receiverSequence: (await rec(lane.receiverRecord)).sequence,
    });
    const ix = {
      ...close,
      accounts: [
        ...close.accounts,
        { address: sourcePage, role: AccountRole.WRITABLE },
      ],
    };
    const included = new Set(ix.accounts.map((x) => x.address));
    assert(
      !users.some(
        (u) =>
          included.has(u.margin) ||
          included.has(u.position) ||
          included.has(u.record),
      ),
    );
    await f.refresh(104n);
    const before = await f.cl();
    await send("collective economic transfer", [ix]);
    const retired = v
      .getLiquidationReceiptDecoder()
      .decode(await read(receipt));
    assert.deepEqual(
      [
        retired.cell.members,
        retired.cell.q,
        retired.equity,
        retired.claimBound,
        retired.drawAtoms,
      ],
      [count, n, 4n * n * unit, 4n * n * unit, 0n],
    );
    const after = await f.cl();
    assert.equal(after.settlementAtoms - before.settlementAtoms, 20n * n);
    const receiver = getV03IsolatedDecoder(7).decode(
      await read(lane.receiverPosition),
    );
    assert.equal(receiver.core.q, n);
    assert.equal(
      getV03IsolatedDecoder(7).decode(await read(maker.position)).core.q,
      -2n * n,
    );
    await f.refresh(125n);
    const requests = users.map((u) => {
      const settle = v.getMaterializeReceiptInstruction({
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
        payer: u.signer,
        signers: [],
        ixs: [
          {
            ...settle,
            accounts: [
              ...settle.accounts,
              { address: u.residual, role: AccountRole.WRITABLE },
            ],
          },
        ],
      };
    });
    await batch("materialize", requests);
    await send("cohort finalize all members", [
      v.getFinalizeReceiptInstruction({ ...funding, receipt, progress }),
    ]);
    const p = v.getLiquidationSettlementDecoder().decode(await read(progress));
    assert.deepEqual(
      [p.paidUnits, p.remaining, p.finalized, p.writtenOffUnits],
      [n * 4n * unit, 0, true, 0n],
    );
    const pool = v.getSettlementShardDecoder().decode(await read(settlement));
    assert.equal(pool.poolSubatoms, n * 16n * unit);
    for (let i = 0; i < count; i += 40) {
      const res = await c.main.rpc.call("getMultipleAccounts", [
        users.slice(i, i + 40).flatMap((u) => [u.margin, u.position]),
        { commitment: "confirmed", encoding: "base64" },
      ]);
      for (const [j, row] of res.value.entries()) {
        const buf = Buffer.from(row.data[0], "base64");
        if (j % 2 === 0)
          assert.equal(getV03MarginDecoder(7).decode(buf).cash, 4n);
        else assert.equal(getV03IsolatedDecoder(7).decode(buf).core.q, 0n);
      }
    }
    await finalize(c, signatures);
    writeFileSync(
      c.dir + "/gpr3.json",
      save({
        pilot,
        count,
        cohort,
        before,
        after,
        price: retired.price,
        draw: retired.drawAtoms,
        transferred: retired.cell.q,
        paid: p.paidUnits,
        pool: pool.poolSubatoms,
        checks: c.main.checks,
      }),
    );
    return;
  }
  async function wave(buy: boolean) {
    const orders = [];
    for (let i = 0; i < count; i += 20)
      orders.push(
        ...(await Promise.all(
          users.slice(i, i + 20).map(async (u) => ({
            payer: u.signer,
            signers: [],
            ixs: [
              await c.order(buy, 1n, buy ? 91n : 119n, [1n], false, [page], {
                nominees: [maker],
                traderSigner: u.signer,
                marketId: id,
                isolatedMargin: u.margin,
                isolatedPosition: u.position,
                fee: 1n,
              }),
            ],
          })),
        )),
      );
    await f.reprice(buy ? 90n : 120n);
    await batch(buy ? "realize" : "open", orders);
  }
  let orderId: bigint | undefined;
  if (mixed) {
    await (await import("./gpr7.js")).openMixed(c, f, users, batch, cross);
  } else if (gpr6) {
    const { openLosses } = await import("./gpr6.js");
    await openLosses(c, f, users, batch);
  } else if (hybrid) {
    const { openGroups } = await import("./gpr5.js");
    orderId = await openGroups(c, f, users, batch);
  } else if (cutoff === 88n) {
    const { shorts } = await import("./gpr4.js");
    await shorts(c, f, users, batch);
  } else {
    await wave(false);
    await wave(true);
  }
  const ip = async (key: Address) =>
    getV03IsolatedDecoder(7).decode(await read(key));
  const rec = async (key: Address) =>
    v.getExecutionRecordDecoder().decode(await read(key));
  const snap = async () =>
    getV03MarketRiskEntryDecoder(7).decode(await read(risk));
  const usersAt = async (cash: bigint, claim: bigint) => {
    for (let i = 0; i < users.length; i += 80) {
      const res = await c.main.rpc.call("getMultipleAccounts", [
        users.slice(i, i + 80).map((u) => u.position),
        { commitment: "confirmed", encoding: "base64" },
      ]);
      for (const row of res.value) {
        const p = getV03IsolatedDecoder(7).decode(
          Buffer.from(row.data[0], "base64"),
        );
        assert.deepEqual(
          [p.cash, p.core.q, p.core.trading, p.core.funding],
          [cash, 0n, claim * unit, 0n],
        );
      }
    }
  };
  if (cutoff !== 88n) await usersAt(40n, 30n);
  const m = await ip(maker.position);
  assert.deepEqual(
    [m.core.q, m.core.basis, m.core.trading],
    mixed
      ? [-((5n * n) / 3n + 1n), (4n - 120n * ((5n * n) / 3n + 1n)) * unit, 0n]
      : gpr6
        ? [-2n * n, -240n * n * unit, 0n]
        : hybrid
          ? [2n - n / 4n, (2n - n / 4n) * 120n * unit, 0n]
          : cutoff === 88n
            ? [0n, 0n, 0n]
            : [-n, -90n * n * unit, 0n],
  );
  assert.equal((await ip(A.position)).cash, principal);
  if (joint) {
    const state = await k("mstate", num(id === 14 ? 15 : 14)),
      otherRisk = await k("risk_snap", zero, num(id === 14 ? 15 : 14));
    const entry = await c.order(true, 1n, 91n, [1n], true, [page], {
      nominees: [maker],
      crossMargin: cross,
      marketId: id,
      otherMarkets: [{ state, risk: otherRisk }],
    });
    await send("shared cross opens " + id, [entry], [c.owner]);
  }
  const epoch = Buffer.alloc(8);
  epoch.writeBigUInt64LE(1n);
  const evidence = await k("default_case", e(domain), num(id), epoch);
  const record = v.getRecordDefaultPendingInstruction({
    payer,
    ...f.input(A),
    position: A.position,
    evidence,
    epoch: 1n,
  });
  const observe = async () => {
    await send("verified default", [
      {
        ...record,
        accounts: [
          ...record.accounts,
          { address: f.keys[0], role: AccountRole.READONLY },
        ],
      },
    ]);
    assert.equal(
      v.getDefaultCaseDecoder().decode(await read(evidence)).deficit,
      (30n * n - principal) * unit,
    );
    await send(
      "eligible claim blocked",
      [await f.pay(mixed ? f.C : users[0], 1n)],
      [mixed ? f.C.signer : users[0].signer],
      6020,
    );
  };
  if (prior) {
    await exercise(c, 15, observe);
    assert.equal((await snap()).settlementStatus, 1);
    assert.equal(
      getV03MarketRiskEntryDecoder(7).decode(
        await read(await k("risk_snap", zero, num(15))),
      ).settlementStatus,
      heldHistory ? 1 : 0,
    );
    await f.reprice(90n);
  } else {
    await observe();
    if (peer) await peer();
  }
  if (btc) await btc();
  const mutate = process.env.RIVALT_GPR_MUTATE === "1";
  const release = (amount: bigint) => {
    const u = users[0];
    return withWithdrawalAccounts(
      v.getReleasePositionCashInstruction({
        owner: u.signer,
        domain,
        margin: u.margin,
        position: u.position,
        layout,
        record: u.record,
        ledger,
        amount,
      }),
      [{ id, state: marketState, risk }],
      [],
    );
  };
  if (mutate || (mixed === "mixed" && count >= 1500)) {
    assert(pilot && !joint && !cohort);
    if (!mixed)
      await send(
        "unpaid face cannot leave as cash",
        [release(41n)],
        [users[0].signer],
        6012,
      );
    const budget = await k("exposure_cap", num(id), zero);
    const adjust = async (toLane: boolean) =>
      getAdjustMakerCapitalInstructionAsync({
        owner: maker.signer,
        domain,
        registration: maker.registration,
        margin: maker.margin,
        lane: maker.lane,
        position: maker.position,
        budget,
        layout,
        record: maker.record,
        amount: 1n,
        toLane,
        expectedMarginSequence: getV03MarginDecoder(7).decode(
          await read(maker.margin),
        ).sequence,
        expectedRecordSequence: (await rec(maker.record)).sequence,
        readonlyWitnesses: toLane ? [] : [marketState, risk],
        writableWitnesses: [f.keys[mixed ? 3 : 1]],
      });
    const current = (await ip(maker.position)).cash;
    const subtract = await adjust(false);
    await send(
      "healthy lane releases during default",
      [subtract],
      [maker.signer],
    );
    assert.equal((await ip(maker.position)).cash, current - 1n);
    await send("reject stale lane revision", [subtract], [maker.signer], 6023);
    await send(
      "restore committed capital during default",
      [await adjust(true)],
      [maker.signer],
    );
    assert.equal((await ip(maker.position)).cash, current);
  }
  const closure = await individualClosure(
    c,
    A.position,
    initial.core.generation,
  );
  const fields = {
    payer,
    ...f.input(A),
    ...lane,
    residual,
    vault,
    closure,
    position: A.position,
    generation: initial.core.generation,
    traderSequence: (await rec(A.record)).sequence,
    receiverSequence: (await rec(lane.receiverRecord)).sequence,
    policyRevision: (await snap()).riskPolicyVersion,
  };
  const insured = v.getLiquidateIsolatedInsuredInstruction({
    ...fields,
    insurance,
    insuranceVault,
    insuranceAuthority,
    journal,
    mint,
    vaultAuthority,
  });
  const accounts = [
    ...insured.accounts.map((x) =>
      pilot && x.address === risk ? { ...x, role: AccountRole.WRITABLE } : x,
    ),
    ...takeoverPages(settlement, [f.keys[0], lane.destKey]),
  ];
  const counters = await marketFeeCounters(market);
  const sweep = await buildUnifiedSweep(funds);
  const seal = {
    ...insured,
    accounts: [
      ...accounts,
      ...[
        fees,
        ...counters,
        maker.position,
        maker.record,
        ...(joint ? [cross] : []),
        ...(historical ? historical.witnesses : []),
      ].map((address) => ({ address, role: AccountRole.READONLY })),
      { address: f.keys[1], role: AccountRole.WRITABLE },
    ],
  };
  if (mixed) {
    // In the large GPR10 experiment, check every opening signature before
    // the long sequential holder review. Only clear verified signatures.
    if (process.env.RIVALT_GPR10 && count >= 5000) {
      await finalize(c, signatures);
      signatures.length = 0;
    }
    const result = await (
      await import("./gpr7.js")
    ).run(
      c,
      f,
      {
        lane,
        seal,
        evidence,
        funds,
        journal,
        sweep,
        principal,
        fee,
        partial,
        cutoff,
        n,
        users,
        batch,
      },
      mixed,
      { ...insured, accounts },
      cross,
    );
    await finalize(c, signatures);
    writeFileSync(
      c.dir + "/gpr3.json",
      save({ ...result, checks: c.main.checks }),
    );
    return;
  }
  if (gpr6) {
    const { measure } = await import("./gpr6.js");
    const result = await measure(
      c,
      f,
      {
        lane,
        seal,
        evidence,
        funds,
        journal,
        sweep,
        principal,
        fee,
        partial,
        cutoff,
        n,
        users,
        batch,
      },
      gpr6,
      { ...insured, accounts },
    );
    await finalize(c, signatures);
    writeFileSync(
      c.dir + "/gpr3.json",
      save({ ...result, checks: c.main.checks }),
    );
    return;
  }
  if (cutoff && pilot) {
    const { moving, grouped } = await import("./gpr4.js");
    const execute = hybrid
      ? (await import("./gpr5.js")).combine
      : cutoff === 88n
        ? grouped
        : moving;
    const outcome = await execute(c, f, {
      orderId,
      lane,
      seal,
      evidence,
      funds,
      journal,
      sweep,
      principal,
      fee,
      partial,
      cutoff,
      n,
      users,
      batch,
    });
    await finalize(c, signatures);
    writeFileSync(
      c.dir + "/gpr3.json",
      save({ ...outcome, checks: c.main.checks }),
    );
    return;
  }
  if (!pilot && cutoff) await f.refresh(cutoff);
  if (heldHistory) {
    assert(joint && pilot && count === 3);
    await send("fold held market " + id, [sweep]);
    const verify = {
      ...seal,
      accounts: [
        ...seal.accounts.map((a) =>
          a.address === maker.record || a.address === maker.position
            ? { ...a, role: AccountRole.WRITABLE }
            : a,
        ),
        { address: evidence, role: AccountRole.WRITABLE },
      ],
    };
    const watched = [
      A.position,
      lane.receiverPosition,
      evidence,
      cross,
      settlement,
      journal,
      vault,
      insuranceVault,
    ];
    const states = () => Promise.all(watched.map((a) => read(a)));
    const before = await states();
    await send(
      historical
        ? "keep receipt and cross obligations separate"
        : "cross row remains outside isolated proof",
      [verify],
      [],
      6012,
    );
    assert.deepEqual(await states(), before);
    assert.equal((await snap()).settlementStatus, 1);
    assert.equal((await ip(A.position)).core.q, n);
    assert.equal((await ip(lane.receiverPosition)).core.q, 0n);
    if (historical) await historical.materialize();
    assert.equal((await snap()).settlementStatus, 1);
    await finalize(c, signatures);
    writeFileSync(
      c.dir + (id === 14 ? "/gpr3.json" : "/secondary.json"),
      save({
        kind: "history",
        id,
        observed: 30n * n - principal,
        borrowerLots: n,
        receiverLots: 0n,
        hold: (await snap()).settlementStatus,
        protected: !!historical,
        checks: c.main.checks,
      }),
    );
    return;
  }
  if (pilot) await send("refuse unswept fees", [seal], [], 6013);
  await send("fold all four and transfer insurance", [sweep]);
  assert((await c.token(insuranceVault)) >= partial);
  await send(
    "ordinary insurance insufficient",
    [{ ...insured, accounts }],
    [],
    6037,
  );
  const before = await c.token(vault);
  const report: Record<string, unknown> = {
    pilot,
    count,
    principal,
    fee,
    partial,
    base,
    custody,
    before,
    face: 30n * n,
    deficit: (cutoff === 89n ? 31n : 30n) * n - principal,
    ...(cutoff ? { cutoff, makerOpen: n * (90n - cutoff) } : {}),
  };
  if (pilot) {
    const reserve = async () => {
      const s = await read(settlement);
      const get = (i: number) =>
        s.readBigUInt64LE(s.length - 80 + 16 * i) +
        (s.readBigInt64LE(s.length - 72 + 16 * i) << 64n);
      return [0, 1, 2, 3, 4].map(get);
    };
    const oldState = await read(A.position);
    await send(
      "missing canonical stripe",
      [
        {
          ...seal,
          accounts: seal.accounts.filter((x) => x.address !== counters[1]),
        },
      ],
      [],
      6013,
    );
    await send(
      "missing active witness",
      [
        {
          ...seal,
          accounts: seal.accounts.filter((x) => x.address !== maker.record),
        },
      ],
      [],
      6012,
    );
    if (joint)
      await send(
        "omit shared cross row",
        [
          {
            ...seal,
            accounts: seal.accounts.filter((x) => x.address !== cross),
          },
        ],
        [],
        6012,
      );
    if (historical)
      await send(
        "retired generation cannot witness",
        [
          {
            ...seal,
            accounts: [
              ...seal.accounts,
              ...historical.stale.map((address) => ({
                address,
                role: AccountRole.READONLY,
              })),
            ],
          },
        ],
        [],
        6023,
      );
    await f.refresh(91n);
    await send("recheck after keeper interruption", [seal], [], 6040);
    await f.refresh(89n);
    await send("open opposing gain precludes seal", [seal], [], 6040);
    await f.refresh(90n);
    assert.deepEqual(await read(A.position), oldState);
    await send(
      "rollback seal and SPL draw on failed second ix",
      [seal, sweep],
      [],
      6009,
    );
    assert.equal(await c.token(vault), before);
    const beforeInsurance = await c.token(insuranceVault);
    const pre = await f.cl();
    await send("partial insurance transfer and atomic seal", [seal]);
    assert.equal((await snap()).settlementStatus, 0);
    const receiver = await ip(lane.receiverPosition),
      debtor = await ip(A.position);
    assert.deepEqual(
      [
        receiver.core.q,
        receiver.core.basis,
        receiver.cash,
        debtor.cash,
        debtor.core.q,
        debtor.core.trading,
      ],
      [n, n * 90n * unit, 30n * n, 0n, 0n, 0n],
    );
    assert.equal(await c.token(vault), before + partial);
    assert.equal(await c.token(insuranceVault), beforeInsurance - partial);
    const post = await f.cl();
    assert.equal(post.settlementAtoms - pre.settlementAtoms, 20n * n);
    assert.equal(pre.activeAtoms - post.activeAtoms, principal);
    const sealed = await reserve();
    assert.deepEqual(
      sealed,
      [30n * n, 20n * n, 20n * n, 30n * n, 10n * n].map((x) => x * unit),
    );
    assert.equal(
      v.getSettlementShardDecoder().decode(await read(settlement)).poolSubatoms,
      0n,
    );
    assert.equal((await rec(lane.receiverRecord)).indexed, 1);
    assert.equal((await rec(A.record)).indexed, 0);
    await usersAt(40n, 30n);
    // A new isolated customer trades on the affected market while every claim is still deferred.
    const buy = prior
      ? await c.order(
          true,
          2n,
          181n,
          [2n],
          false,
          [page, { ...page, side: "long" }],
          {
            nominees: [maker],
            traderSigner: f.C.signer,
            marketId: id,
            isolatedMargin: f.C.margin,
            isolatedPosition: f.C.position,
          },
        )
      : await f.makeOrder(f.C, true, 90n, 91n, 1n);
    await send("fresh exposure before conversion", [buy], [f.C.signer]);
    assert.equal((await ip(f.C.position)).core.q, 1n);
    assert.equal(
      (await ip(maker.position)).core.q,
      -n - 1n - BigInt(joint) - BigInt(prior),
    );
    if (joint) {
      const shared = getV03MarginDecoder(7).decode(await read(cross));
      assert.deepEqual(
        shared.slots.map((x) => [x.market, x.q]),
        [
          [14, 1n],
          [15, 1n],
        ],
      );
      assert.equal(shared.cash, 298n);
    }
    assert.deepEqual(await reserve(), sealed);
    const u = users[0];
    const staleOrder = await c.order(false, 1n, 89n, [1n], false, [page], {
      nominees: [maker],
      traderSigner: u.signer,
      marketId: id,
      isolatedMargin: u.margin,
      isolatedPosition: u.position,
      fee: 1n,
    });
    await send(
      "cannot trade through unconverted credit",
      [staleOrder],
      [u.signer],
      6020,
    );
    await send(
      "decline partial reserve release",
      [await f.pay(u, 1n)],
      [u.signer],
      6012,
    );
    await send("rollback overclaim", [await f.pay(u, 30n)], [u.signer], 6012);
    if (process.env.RIVALT_GPR_SECOND === "1") {
      assert(!joint && !cohort);
      await f.refresh(40n);
      const next = Buffer.alloc(8);
      next.writeBigUInt64LE(2n);
      const evidence2 = await k("default_case", e(domain), num(id), next);
      const second = v.getRecordDefaultPendingInstruction({
        payer,
        ...f.input(f.C),
        position: f.C.position,
        evidence: evidence2,
        epoch: 2n,
      });
      await send("second verified default with first reserve intact", [
        {
          ...second,
          accounts: [
            ...second.accounts,
            { address: f.keys[2], role: AccountRole.READONLY },
          ],
        },
      ]);
      const again = await snap();
      assert.equal(again.defaultEpoch, 2n);
      assert.equal(again.settlementStatus, 1);
      const loss = v
        .getDefaultCaseDecoder()
        .decode(await read(evidence2)).deficit;
      assert.equal(loss, 9n * unit);
      await send(
        "prior award blocked by new hold",
        [await f.pay(u, 20n)],
        [u.signer],
        6020,
      );
      assert.deepEqual(await reserve(), sealed);
      assert.deepEqual(await f.cl(), post);
      await usersAt(40n, 30n);
      await finalize(c, signatures);
      writeFileSync(
        c.dir + "/gpr3.json",
        save({
          ...report,
          second: { sealed, loss, epoch: again.defaultEpoch },
          checks: c.main.checks,
        }),
      );
      return;
    }
    const claims = await Promise.all(
      users.map(async (u) => ({
        payer: u.signer,
        signers: [],
        ixs: [await f.pay(u, 20n)],
      })),
    );
    await batch("redeem", claims);
    await usersAt(60n, 0n);
    assert.deepEqual(await reserve(), [
      sealed[0],
      sealed[1],
      0n,
      0n,
      sealed[4],
    ]);
    assert.equal((await f.cl()).settlementAtoms, pre.settlementAtoms);
    assert.equal(await c.token(vault), before + partial);
    await send("refuse repeated claim", [await f.pay(u, 1n)], [u.signer], 6012);
    if (mutate) {
      const withdraw = v.getWithdrawInstruction({
        owner: u.signer,
        domain,
        margin: u.margin,
        ledger,
        mint,
        vaultAuthority,
        vault,
        wallet: u.wallet.address,
        amount: 60n,
      });
      await send(
        "pay through to external owner wallet",
        [release(60n), withdraw],
        [u.signer],
      );
      assert.equal((await ip(u.position)).cash, 0n);
      assert.equal(await c.token(u.wallet.address), 60n);
      assert.equal(await c.token(vault), before + partial - 60n);
      report.external = 60n;
    }
    if (historical) await historical.materialize();
    report.proof = {
      sealed,
      pre,
      post,
      after: await f.cl(),
      beforeInsurance,
      afterInsurance: await c.token(insuranceVault),
    };
  } else assert.equal((await snap()).settlementStatus, 1);
  await finalize(c, signatures);
  writeFileSync(
    c.dir + (id === 14 ? "/gpr3.json" : "/secondary.json"),
    save({ ...report, checks: c.main.checks }),
  );
}

async function finalize(c: SettlementHarness, signatures: string[]) {
  for (let i = 0; i < signatures.length; i += 160) {
    const sigs = signatures.slice(i, i + 160);
    await eventually(
      () =>
        c.main.rpc.call("getSignatureStatuses", [
          sigs,
          { searchTransactionHistory: true },
        ]),
      (out) =>
        out.value.every(
          (s: { err: unknown; confirmationStatus: string } | null) =>
            s && s.err === null && s.confirmationStatus === "finalized",
        ),
      "burst finality",
      75000,
    );
  }
  await c.main.flush();
  console.log("Finalized all", signatures.length, "burst transactions");
}

async function freezeOld(
  c: SettlementHarness,
  f: Awaited<ReturnType<typeof createCounterpartyFixture>>,
  funds: Parameters<typeof v.getFinalizeReceiptInstruction>[0] extends infer T
    ? Omit<T, "receipt" | "progress">
    : never,
) {
  const { B, C, id, maker, send } = f;
  const { domain, payer, k, e, read, ledger } = c;
  const { market, marketState, risk, layout } = f.input(B);
  const lane = await fundReceiver(c, f, 260, c.owner, c.wallet, 1n, 30n, 0n);
  const residual = await traderEntitlement(c, B);
  await send("old cohort reserve identities", [
    v.getPreparePositionRecordInstruction({
      payer,
      layout,
      margin: lane.receiver,
      position: lane.receiverPosition,
      record: lane.receiverRecord,
    }),
    v.getPrepareTraderResidualInstruction({
      payer,
      domain,
      margin: B.margin,
      residual,
    }),
  ]);
  const page: RiskPage = { market: id, side: "short", shard: 0, index: 0n };
  await f.reprice(108n);
  const b = await c.order(
    true,
    1n,
    109n,
    [1n],
    false,
    [page, { ...page, side: "long" }],
    {
      nominees: [maker],
      traderSigner: B.signer,
      marketId: id,
      isolatedMargin: B.margin,
      isolatedPosition: B.position,
    },
  );
  await send("previous cohort entry", [b], [B.signer]);
  await f.reprice(90n);
  const rec = async (address: Address) =>
    v.getExecutionRecordDecoder().decode(await read(address));
  const old = await rec(B.record);
  assert.equal(old.offset, 29);
  const sourcePage = f.keys[0];
  const origin = {
    sourcePage,
    side: 0,
    pageId: 0n,
    offset: old.offset,
    riskShard: 0,
    incarnation: old.incarnation,
    generation: old.cohortGeneration,
  };
  const u64 = (x: bigint) => {
    const b = Buffer.alloc(8);
    b.writeBigUInt64LE(x);
    return b;
  };
  const receipt = await k(
    "receipt",
    e(domain),
    e(sourcePage),
    Uint8Array.of(origin.offset),
    u64(origin.incarnation),
    u64(origin.generation),
  );
  const progress = await k("receipt_settle", e(receipt));
  const close = v.getLiquidateCohortInstruction({
    ...funds,
    ...lane,
    payer,
    marketState,
    risk,
    layout,
    origin,
    receipt,
    progress,
    policyRevision: getV03MarketRiskEntryDecoder(7).decode(await read(risk))
      .riskPolicyVersion,
    receiverSequence: (await rec(lane.receiverRecord)).sequence,
  });
  await send("reserve old receipt without materializing", [
    {
      ...close,
      accounts: [
        ...close.accounts,
        { address: sourcePage, role: AccountRole.WRITABLE },
      ],
    },
  ]);
  const oldBytes = await read(receipt),
    oldPosition = await read(B.position);
  const frozen = v.getLiquidationReceiptDecoder().decode(oldBytes);
  assert.deepEqual(
    [frozen.cell.members, frozen.equity, frozen.claimBound, frozen.drawAtoms],
    [1, 2n * unit, 2n * unit, 0n],
  );
  const sell = await c.order(false, 1n, 89n, [1n], false, [page], {
    nominees: [maker],
    traderSigner: C.signer,
    marketId: id,
    isolatedMargin: C.margin,
    isolatedPosition: C.position,
  });
  await send("old matching maker closes", [sell], [C.signer]);
  await send(
    "authorized payment excludes receipt reserve",
    [await f.pay({ ...C, ...maker }, 18n)],
    [maker.signer],
  );
  assert.equal(
    v.getSettlementShardDecoder().decode(await read(f.settlement)).poolSubatoms,
    0n,
  );
  return {
    witnesses: [
      C.position,
      C.record,
      lane.receiverPosition,
      lane.receiverRecord,
    ],
    stale: [B.record, B.position],
    materialize: async () => {
      assert.deepEqual(await read(receipt), oldBytes);
      assert.deepEqual(await read(B.position), oldPosition);
      const settle = v.getMaterializeReceiptInstruction({
        domain,
        market,
        ledger,
        margin: B.margin,
        position: B.position,
        record: B.record,
        receipt,
        progress,
      });
      await send("settle still protected older generation", [
        {
          ...settle,
          accounts: [
            ...settle.accounts,
            { address: residual, role: AccountRole.WRITABLE },
          ],
        },
      ]);
      assert.equal(
        getV03MarginDecoder(7).decode(await read(B.margin)).cash,
        2n,
      );
      await send("retire historical reserve", [
        v.getFinalizeReceiptInstruction({ ...funds, receipt, progress }),
      ]);
      assert.equal(
        v.getLiquidationSettlementDecoder().decode(await read(progress))
          .finalized,
        true,
      );
    },
  };
}
