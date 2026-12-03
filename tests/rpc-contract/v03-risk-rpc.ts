import { clearingSchema } from "./v03-profile.js";
/** Authenticated local marks and the immutable order signing domain over real RPC/WS. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import {
  address,
  getAddressEncoder,
  getProgramDerivedAddress,
  getBase58Encoder,
  type Address,
  type ReadonlyUint8Array,
  type Instruction,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { getTransferSolInstruction } from "@solana-program/system";
import * as o from "@rivalt/sdk/v03-test-oracle";
import * as v from "@rivalt/sdk/v03";
import { fixtureKey, payerKey } from "./harness.js";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";
import type { ExpectedInstructionError } from "./instruction-errors.js";

const parent = process.env.RIVALT_RUN_DIR!,
  dir = parent + "/risk-inputs";
mkdirSync(dir);
const { identities } = JSON.parse(
  readFileSync(parent + "/custody.json", "utf8"),
);
const payer = await payerKey(),
  governance = await Keypair.fromSeed(
    createHash("sha256").update("rivalt/v0.3/local-only/governance").digest(),
  );
const authority = await fixtureKey("timed-mark-reporter");
const program = v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  producer = o.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS;
const domain = address(identities.domain),
  enc = getAddressEncoder(),
  zero4 = new Uint8Array(4);
const pda = async (
  programAddress: Address,
  ...seeds: (string | ReadonlyUint8Array)[]
) => (await getProgramDerivedAddress({ programAddress, seeds }))[0];
const protocol = await pda(program, "cfg"),
  signing = await pda(program, "sign", enc.encode(domain));
const [market] = await v.findMarketPda({ id: 0 }),
  marketState = await pda(program, "mstate", zero4);
const feed = await pda(producer, "mark", enc.encode(authority.address), zero4);
const risk = await pda(program, "risk_snap", new Uint8Array(2), zero4);
const { h, rpc, checks, flush, ws } = await openCanonicalRpcHarness(
  process.env.RIVALT_RPC_URL!,
  process.env.RIVALT_WS_URL!,
  dir,
  { instructionConformance: () => false, deferFinality: true },
);
const read = async (k: Address) => {
  const b = await h.read(k);
  assert(b, k);
  return b;
};
const state = async () =>
  v.getMarketRiskEntryDecoder().decode(await read(risk));
const send = async (
  label: string,
  ix: Instruction[],
  signers: Keypair[] = [],
  err?: ExpectedInstructionError,
) => {
  const keys = [risk, marketState, signing, feed, market];
  const snapshot = () => Promise.all(keys.map((k) => h.read(k)));
  const before = err === undefined ? null : await snapshot();
  await h.send(label, ix, signers, err);
  if (before) assert.deepEqual(await snapshot(), before, label);
};
try {
  const started = performance.now();
  const genesis = Uint8Array.from(
    getBase58Encoder().encode(await rpc.call("getGenesisHash")),
  );
  assert.equal(genesis.length, 32);
  const bind = { governance, protocol, domain, signing, genesis };
  await send(
    "refuse empty cluster binding",
    [
      v.getInitializeSigningDomainInstruction({
        ...bind,
        genesis: new Uint8Array(32),
      }),
    ],
    [governance],
    6002,
  );
  await send(
    "bind signing domain to local genesis",
    [v.getInitializeSigningDomainInstruction(bind)],
    [governance],
  );
  const signedDomain = v
    .getOrderSigningDomainDecoder()
    .decode(await read(signing));
  assert.deepEqual(Buffer.from(signedDomain.genesis), Buffer.from(genesis));
  assert.equal(signedDomain.signatureVersion, clearingSchema);
  assert.equal(signedDomain.domain, domain);
  await send("fund independent local mark publisher", [
    getTransferSolInstruction({
      source: payer,
      destination: authority.address,
      amount: 100_000_000n,
    }),
  ]);
  await send(
    "create timed BTC source",
    [o.getInitializeInstruction({ authority, feed, market: 0 })],
    [authority],
  );
  const govern = { governance, protocol, domain, market, marketState };
  await send(
    "configure authenticated mark source",
    [
      v.getConfigureMarketInstruction({
        ...govern,
        revision: 4n,
        riskFeed: feed,
        initialBps: 1000,
        maintenanceBps: 500,
      }),
    ],
    [governance],
  );
  await send(
    "initialize pending BTC risk entry",
    [
      v.getInitializeLocalRiskInstruction({
        ...govern,
        risk,
        confidenceBps: 100,
      }),
    ],
    [governance],
  );
  const mixed = process.env.RIVALT_V03_NATIVE_MIXED === "1";
  const funding = await pda(program, "fund", zero4),
    accumulator = await pda(program, "fund_acc", zero4);
  if (mixed)
    await send(
      "enroll mixed-workload market before first mark",
      [
        v.getInitializeFundingInstruction({
          ...govern,
          risk,
          funding,
          accumulator,
          compressed: false,
          impactAtoms: 150n,
          hourlyCapBps: 100,
          maxDeviationBps: 2500,
          universeRevision: 1n,
          makers: [100, 200, 300],
        }),
      ],
      [governance],
    );
  const refreshArgs = {
    domain,
    market,
    marketState,
    risk,
    feed,
  };
  const refresh = mixed
    ? v.getRefreshFundingMarkInstruction({ ...refreshArgs, funding })
    : v.getRefreshRiskSnapshotInstruction(refreshArgs);
  const initial = await state();
  assert.equal(initial.price, 0n);
  assert.equal(initial.sequence, 0n);
  assert.equal(initial.nextFundingTime % 3600n, 0n);
  const immutable = (a: typeof initial) => [
    a.fundingIndex,
    a.fundingEpoch,
    a.nextFundingTime,
    a.riskPolicyVersion,
    a.settlementStatus,
    a.defaultEpoch,
  ];
  const publish = (expected: bigint, price: bigint, confidence: bigint) =>
    o.getPublishInstruction({ authority, feed, expected, price, confidence });
  await send("refuse unpublished mark", [refresh], [], 6016);
  await send(
    "publish clock-stamped price",
    [publish(0n, 100_000_000n, 1_000_000n)],
    [authority],
  );
  await send("refresh at confidence boundary", [refresh]);
  let accepted = await state();
  const source = o.getLocalMarkDecoder().decode(await read(feed));
  assert.deepEqual(
    [
      accepted.price,
      accepted.confidence,
      accepted.sourceSequence,
      accepted.publishTime,
      accepted.publishSlot,
    ],
    [
      source.price,
      source.confidence,
      source.sequence,
      source.time,
      source.slot,
    ],
  );
  assert.deepEqual(immutable(accepted), immutable(initial));
  await send("refuse repeated observation", [refresh], [], 6018);
  await send(
    "refuse foreign source address",
    [
      mixed
        ? v.getRefreshFundingMarkInstruction({
            ...refreshArgs,
            funding,
            feed: domain,
          })
        : v.getRefreshRiskSnapshotInstruction({ ...refreshArgs, feed: domain }),
    ],
    [],
    6016,
  );
  await send(
    "publish excessive confidence interval",
    [publish(1n, 100_000_000n, 1_000_001n)],
    [authority],
  );
  await send("refuse excessive confidence", [refresh], [], 6017);
  await send("publish zero price", [publish(2n, 0n, 0n)], [authority]);
  await send("refuse zero price", [refresh], [], 6016);
  await send(
    "publish valid replacement",
    [publish(3n, 98_000_000n, 12_000n)],
    [authority],
  );
  await send(
    "rollback a refresh followed by duplicate",
    [refresh, refresh],
    [],
    6018,
  );
  await send("refresh replacement mark", [refresh]);
  accepted = await state();
  assert.deepEqual(immutable(accepted), immutable(initial));
  assert.deepEqual(
    [
      accepted.sourceSequence,
      accepted.sequence,
      accepted.price,
      accepted.configRevision,
    ],
    [4n, 2n, 98_000_000n, 5n],
  );
  const confirmedElapsedMs = performance.now() - started;
  await flush();
  const storage = await Promise.all(
    [signing, feed, risk].map(async (key) => {
      const { value } = await rpc.call("getAccountInfo", [
        key,
        { encoding: "base64", commitment: "finalized" },
      ]);
      return {
        key,
        bytes: Buffer.from(value.data[0], "base64").length,
        lamports: String(value.lamports),
      };
    }),
  );
  writeFileSync(
    dir + "/summary.json",
    JSON.stringify(
      {
        risk,
        feed,
        confirmedElapsedMs,
        storage,
        domain,
        market,
        stats: checks,
        final: {
          price: String(accepted.price),
          sequence: String(accepted.sequence),
          sourceSequence: String(accepted.sourceSequence),
          publishSlot: String(accepted.publishSlot),
          publishTime: String(accepted.publishTime),
          confidence: String(accepted.confidence),
        },
      },
      null,
      2,
    ),
  );
} finally {
  try {
    await flush();
  } finally {
    ws.close();
  }
}
