/** L15. Wallet transactions, oracle consumption, impact reporting and risk queries share a scheduler. */
import assert from "node:assert/strict";
import { mkdirSync, writeFileSync } from "node:fs";
import type { Address, Instruction } from "@solana/kit";
import type { Keypair, AddressLookupTableAccount } from "@solana/web3.js";
import { getTransferSolInstruction } from "@solana-program/system";
import { getMintToInstruction } from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import * as m from "@rivalt/sdk/v03-maker";
import * as o from "@rivalt/sdk/v03-test-oracle";
import * as resting from "@rivalt/sdk/v03-orders";
import {
  buildV03RestingPlacement,
  buildV03RestingCancellation,
  withWithdrawalAccounts,
} from "@rivalt/sdk/v03-execution";
import { readV03FundingReport } from "@rivalt/sdk/v03-funding";
import { getV03MarginDecoder, getV03IsolatedDecoder, getV03MarketRiskEntryDecoder, v03QuoteUnits } from "@rivalt/sdk/v03-preparation";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import type { NativeTrader } from "./v03-native-fills.js";
import { fixtureKey } from "./harness.js";

type Offer = {
  kind: string;
  signer: Keypair;
  instructions: Instruction[];
  expected?: number;
};
export async function prepareMixed(c: SettlementHarness) {
  const {
    h,
    owner,
    payer,
    makers,
    mint,
    domain,
    ledger,
    protocol,
    governance,
    mid,
    risk,
    marketState,
    layout,
    k,
    read,
    wallet,
    vault,
    vaultAuthority,
  } = c;
  const a = makers[1],
    b = makers[2];
  const margin = await c.root(owner.address, 90),
    record = await c.rec(margin);
  const depositMargin = await c.root(a.signer.address, 91),
    withdrawMargin = await c.root(b.signer.address, 92);
  for (const [signer, source, id, key] of [
    [owner, wallet, 90, margin],
    [a.signer, a.source.address, 91, depositMargin],
    [b.signer, b.source.address, 92, withdrawMargin],
  ] as const) {
    await h.send(
      "portfolio create mixed funded wallet " + id,
      [
        getTransferSolInstruction({
          source: payer,
          destination: signer.address,
          amount: 40_000_000n,
        }),
        getMintToInstruction({
          mint,
          token: source,
          mintAuthority: payer,
          amount: 50n,
        }),
        v.getCreateMarginInstruction({
          owner: signer,
          domain,
          margin: key,
          id,
          mode: 1,
        }),
        c.moveDeposit(signer, source, key, 30n),
        ...(id === 90
          ? [v.getPrepareCrossRecordInstruction({ payer, margin: key, record })]
          : []),
      ],
      [signer],
    );
  }
  const market = await k("market", mid),
    signing = await k("sign", c.e(domain)),
    funding = await k("fund", mid),
    accumulator = await k("fund_acc", mid);
  const reporter = await fixtureKey("impact-attestor"),
    authority = await fixtureKey("timed-mark-reporter");
  const role = await k(
    "role",
    c.zero,
    mid,
    Uint8Array.of(1),
    c.e(reporter.address),
  );
  const feed = await c.pda(
    o.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS,
    "mark",
    c.e(authority.address),
    mid,
  );
  await h.send(
    "portfolio fund and authorize mixed impact reporter",
    [
      getTransferSolInstruction({
        source: payer,
        destination: reporter.address,
        amount: 40_000_000n,
      }),
      v.getGrantRoleInstruction({
        governance,
        protocol,
        domain,
        market,
        tag: 1,
        key: reporter.address,
        role,
        expiry: BigInt(Math.floor(Date.now() / 1000)) + 3600n,
      }),
    ],
    [governance],
  );
  const code = v.getOrderSigningDomainDecoder().decode(await read(signing));
  const state = async (key: Address) =>
    getV03MarginDecoder(6).decode(await read(key));
  const acct = {
    owner: b.signer,
    domain,
    margin: withdrawMargin,
    ledger,
    mint,
    vaultAuthority,
    vault,
    wallet: b.source.address,
  };
  const beforeWallets = await Promise.all(
    [a.source.address, b.source.address].map(c.token),
  );
  return {
    async run(
      traders: NativeTrader[],
      tables: AddressLookupTableAccount[],
      build: (u: NativeTrader, i: number) => Promise<Instruction>,
      renew: () => Promise<void>,
      verify: () => Promise<void>,
    ) {
      const path = c.dir + "/mixed";
      mkdirSync(path);
      const sponsors = new Map<string, Keypair>();
      let waiting = 0,
        total = 0,
        release!: () => void,
        barrier!: Promise<void>,
        begin = 0;
      const bench = await openCanonicalRpcHarness(
        process.env.RIVALT_RPC_URL!,
        process.env.RIVALT_WS_URL!,
        path,
        {
          deferFinality: true,
          finalityTimeoutMs: 60000,
          instructionConformance: () => false,
          lookupTables: () => tables,
          heapSize: () => 256 * 1024,
          computeUnitLimit: () => 1400000,
          payerFor: (l) => sponsors.get(l),
          beforeBroadcast: async () => {
            if (++waiting === total) {
              begin = performance.now();
              release();
            }
            await barrier;
          },
        },
      );
      const reports = [];
      let stale: Instruction | undefined;
      try {
        for (let round = 0; round < 6; round++) {
          await renew();
          // Refresh the authoritative source before calculating the attestation. Price publication below
          // can race this sample without changing the digest of the quotes already observed.
          const mark = o.getLocalMarkDecoder().decode(await read(feed));
          await h.send(
            "portfolio publish mixed oracle " + round,
            [
              o.getPublishInstruction({
                authority,
                feed,
                expected: mark.sequence,
                price: 98_000_000n,
                confidence: 0n,
              }),
            ],
            [authority],
          );
          await h.send("portfolio authenticate mixed oracle " + round, [
            v.getRefreshFundingMarkInstruction({
              domain,
              market,
              marketState,
              risk,
              feed,
              funding,
            }),
          ]);
          const observed = await readV03FundingReport(c.main.rpc, 0, 0, 6);
          assert(observed.kind === "ready", observed.kind);
          const recordState = v
              .getExecutionRecordDecoder()
              .decode(await read(record)),
            marginState = await state(margin);
          const id = BigInt(Math.floor(round / 2) + 1),
            idBytes = Buffer.alloc(8);
          idBytes.writeBigUInt64LE(id);
          const order = await k("resting", c.e(margin), idBytes),
            place = round % 2 === 0;
          const terms = {
            limitPrice: 100_000_000n,
            explicit: false,
            partial: false,
            reduceOnly: false,
            trigger: 0,
            triggerPrice: 0n,
          };
          const orderOps = place
            ? [
                resting.getInitializeRestingOrderInstruction({
                  signer: owner,
                  margin,
                  order,
                  id,
                }),
                await buildV03RestingPlacement(
                  {
                    signer: owner,
                    domain,
                    signing,
                    market,
                    marketState,
                    risk,
                    layout,
                    margin,
                    record,
                    order,
                    terms,
                    marketArg: 0,
                    genesis: code.genesis,
                    schema: 6,
                    signatureVersion: 6,
                    buy: true,
                    quantity: 1n,
                    allIn: 101n,
                    maxFee: 1n,
                    expectedMarginSequence: marginState.sequence,
                    expectedSequence: recordState.sequence,
                    expectedGeneration: 1n,
                    nonce: recordState.orderNonce,
                    expirySlot:
                      BigInt(
                        await c.main.rpc.call("getSlot", [
                          { commitment: "confirmed" },
                        ]),
                      ) + 4000n,
                    expiryTime: BigInt(Math.floor(Date.now() / 1000)) + 600n,
                    candidates: [
                      {
                        id: makers[0].id,
                        authorityEpoch: 1n,
                        controlEpoch: 1n,
                        shapeEpoch: 1n,
                        depthEpoch: 1n,
                        exactLots: 0n,
                      },
                    ],
                    revision: 0n,
                  },
                  { pages: [] },
                ),
              ]
            : [
                await buildV03RestingCancellation(
                  {
                    signer: owner,
                    domain,
                    market,
                    layout,
                    margin,
                    record,
                    order,
                    revision: 1n,
                  },
                  { pages: [] },
                ),
              ];
          const fills = await Promise.all(traders.map(build));
          const offers: Offer[] = fills.map((ix, i) => ({
            kind: "fill " + i,
            signer: traders[i].signer,
            instructions: [ix],
          }));
          const prior = m.getPriceDecoder().decode(await read(a.price));
          offers.push(
            {
              kind: "deposit",
              signer: a.signer,
              instructions: [
                c.moveDeposit(a.signer, a.source.address, depositMargin, 1n),
              ],
            },
            {
              kind: "withdraw",
              signer: b.signer,
              instructions: [
                withWithdrawalAccounts(
                  v.getWithdrawInstruction({ ...acct, amount: 1n }),
                  [],
                ),
              ],
            },
            {
              kind: place ? "place" : "cancel",
              signer: owner,
              instructions: orderOps,
            },
            {
              kind: "sample",
              signer: reporter,
              instructions: [
                v.getSamplePremiumInstruction({
                  reporter,
                  domain,
                  market,
                  marketState,
                  risk,
                  funding,
                  accumulator,
                  role,
                  ...observed.report,
                }),
              ],
            },
            {
              kind: "reprice",
              signer: a.signer,
              instructions: [c.publish(a, prior.sequence, 99n)],
            },
          );
          if (stale)
            offers.push({
              kind: "refuse stale fill",
              signer: traders[0].signer,
              instructions: [stale],
              expected: 6025,
            });
          stale = fills[0];
          waiting = 0;
          total = offers.length;
          barrier = new Promise<void>((r) => {
            release = r;
          });
          const at = bench.checks.length;
          const before = performance.now();
          const riskJob = async () => {
            await barrier;
            const snaps = await c.main.rpc.call("getMultipleAccounts", [
              [risk, ...traders.map((u) => u.position)],
              { commitment: "confirmed", encoding: "base64" },
            ]);
            const decoded = (i: number) => {
              const row = snaps.value[i];
              assert.equal(row.owner, v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS);
              return Buffer.from(row.data[0], "base64");
            };
            const sample = getV03MarketRiskEntryDecoder(6).decode(decoded(0));
            const units = v03QuoteUnits(6);
            const mark = sample.price * units.perPriceSubatom;
            const surpluses = traders.map((_, i) => {
              const p = getV03IsolatedDecoder(6).decode(decoded(i + 1));
              const { q, basis, trading, funding, checkpoint } = p.core;
              assert(q === BigInt(round) || q === BigInt(round + 1));
              const equity = p.cash * units.perAtom + p.fundedRemainder + trading + funding +
                q * (mark - sample.fundingIndex) - basis + checkpoint;
              const surplus = equity * 10_000n - q * mark * BigInt(sample.maintenanceBps);
              // At the authenticated 98-atom entry mark each lot has paid one fee atom.
              assert.equal(surplus, ((1001n - q) * 10_000n - q * 98n * 500n) * units.perAtom);
              return surplus;
            });
            return { ms: performance.now() - begin, slot: snaps.context.slot, surpluses };
          };
          let confirmations: number[], riskCheck: Awaited<ReturnType<typeof riskJob>>;
          try {
            [confirmations, riskCheck] = await Promise.all([
              Promise.all(
                offers.map(async (item) => {
                  const label = round + " " + item.kind;
                  sponsors.set(label, item.signer);
                  await bench.h.send(
                    label,
                    item.instructions,
                    [],
                    item.expected,
                  );
                  return performance.now();
                }),
              ),
              riskJob(),
            ]);
          } finally {
            release();
          }
          await bench.flush();
          await verify();
          const step = BigInt(round + 1);
          assert.equal((await state(depositMargin)).cash, 30n + step);
          assert.equal((await state(withdrawMargin)).cash, 30n - step);
          assert.deepEqual(
            await Promise.all(
              [a.source.address, b.source.address].map(c.token),
            ),
            [beforeWallets[0] - step, beforeWallets[1] + step],
          );
          const saved = resting
            .getRestingOrderDecoder()
            .decode(await read(order));
          if (place) assert(saved.risk + saved.feeLeft > 0n);
          assert.equal(
            (await state(margin)).reserved,
            place ? saved.risk + saved.feeLeft : 0n,
          );
          assert.equal((await state(margin)).cash, 30n);
          assert.equal(
            v.getFundingAccumulatorDecoder().decode(await read(accumulator))
              .sequence,
            step,
          );
          const wallMs = Math.max(...confirmations) - begin,
            checks = bench.checks.slice(at);
          assert.equal(checks.length, offers.length);
          const times = confirmations.map(end => end - begin).sort((a,b) => a-b);
          reports.push({
            round,
            offered: offers.length,
            success: checks.filter((r) => !r.error).length,
            refused: checks.filter((r) => r.error).length,
            goodput: (checks.filter((r) => !r.error).length * 1000) / wallMs,
            wallMs,
            buildAndAuditMs: performance.now() - before,
            riskMs: riskCheck.ms,
            riskSlot: riskCheck.slot,
            healthSurpluses: riskCheck.surpluses,
            confirmationP50Ms: times[Math.ceil(times.length * 0.5) - 1],
            confirmationP95Ms: times[Math.ceil(times.length * 0.95) - 1],
            remainingQueue: offers.length - checks.length,
            checks,
          });
          writeFileSync(path + "/summary.json", c.serialized(reports));
        }
      } finally {
        try { await bench.flush(); } finally { bench.ws.close(); }
      }
    },
  };
}
