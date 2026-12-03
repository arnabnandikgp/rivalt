/** BK16 and L04 preparation on the native scheduler. All paid accounts start empty. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import {
  getAddressEncoder,
  getBase58Decoder,
  getProgramDerivedAddress,
  type Address,
} from "@solana/kit";
import { Connection, Keypair } from "@solana/web3.js";
import {
  getCreateAccountInstruction,
  getTransferSolInstruction,
} from "@solana-program/system";
import {
  getInitializeMint2Instruction,
  TOKEN_PROGRAM_ADDRESS,
} from "@solana-program/token";
import { signCanonicalInstructions } from "@rivalt/sdk";
import * as v from "@rivalt/sdk/v03";
import {
  riskDirectoryPath,
  riskPageAddress,
} from "@rivalt/sdk/v03-preparation";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";
import { payerKey } from "./harness.js";
import { eventually } from "./wire.js";

const directory = process.env.RIVALT_RUN_DIR!;
const url = process.env.RIVALT_RPC_URL!;
const setup = directory + "/setup";
mkdirSync(setup);
const { h, rpc, ws, flush } = await openCanonicalRpcHarness(
  url,
  process.env.RIVALT_WS_URL!,
  setup,
  {
    instructionConformance: () => false,
    deferFinality: true,
    finalityTimeoutMs: 60000,
  },
);
const actor = (role: string) =>
  Keypair.fromSeed(
    createHash("sha256")
      .update("rivalt/v0.3/local-only/" + role)
      .digest(),
  );
const governance = await actor("governance"),
  payer = await payerKey(),
  mint = await actor("scheduler-mint");
const payers = await Promise.all(
  Array.from({ length: 32 }, (_, i) => actor("page-scheduler/" + i)),
);
const pda = async (...seeds: (string | Uint8Array)[]) =>
  (
    await getProgramDerivedAddress({
      programAddress: v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
      seeds,
    })
  )[0];
const u32 = (n: number) => {
  const b = Buffer.alloc(4);
  b.writeUInt32LE(n);
  return b;
};
const zero = Buffer.alloc(2),
  protocol = await pda("cfg"),
  domain = await pda("domain", zero);
const vaultAuthority = await pda("vault_auth", zero, zero),
  ledger = await pda("cash", zero, zero);
const vault = await pda(
  "vault",
  zero,
  zero,
  Uint8Array.from(getAddressEncoder().encode(mint.address)),
);
const connection = new Connection(url, "confirmed"),
  reports: object[] = [];
const write = (file: string, data: unknown) =>
  writeFileSync(
    directory + "/" + file,
    JSON.stringify(
      data,
      (_k, v) => (typeof v === "bigint" ? v.toString() : v),
      2,
    ),
  );
type Distribution = "one-leaf" | "striped" | "same-page";
async function runWave(
  market: number,
  shards: number,
  distribution: Distribution,
  leaves: Address[],
) {
  const targets = await Promise.all(
    payers.map(async (signer, i) => {
      const shard =
        distribution === "one-leaf"
          ? 0
          : distribution === "same-page"
            ? shards - 1
            : i % shards;
      const index =
        distribution === "same-page"
          ? 1n
          : BigInt((distribution === "striped" ? 32 : 0) + i);
      const page = await riskPageAddress({
          market,
          shard,
          side: "long",
          index,
        }),
        leaf = leaves[shard];
      const ix = v.getPrepareTickPageInstruction({
        payer: signer,
        leaf,
        page,
        pageId: index,
      });
      const { transaction, wireBytes } = await signCanonicalInstructions(
        connection,
        signer,
        [ix],
        {
          computeUnitLimit: 120000,
          loadedAccountsDataSizeLimit: 8 * 1024 * 1024,
        },
      );
      const wire = Buffer.from(transaction.serialize()).toString("base64"),
        signature = getBase58Decoder().decode(transaction.signatures[0]);
      const simulation = await rpc.call("simulateTransaction", [
        wire,
        { encoding: "base64", sigVerify: true, commitment: "confirmed" },
      ]);
      assert.equal(simulation.value.err, null);
      assert(Number.isSafeInteger(simulation.value.loadedAccountsDataSize));
      const msg = transaction.message;
      assert(msg.version === 0 && msg.addressTableLookups.length === 0);
      const writable = msg.staticAccountKeys
        .map((k) => k.toBase58())
        .filter((_, i) => msg.isAccountWritable(i));
      assert.deepEqual(
        [...writable].sort(),
        [signer.address, page, leaf].sort(),
      );
      return {
        signature,
        wire,
        wireBytes,
        loaded: simulation.value.loadedAccountsDataSize as number,
        keys: msg.staticAccountKeys.length,
        writable,
        shard,
        index,
        leaf,
        page,
      };
    }),
  );
  assert.equal(new Set(targets.map((t) => t.signature)).size, payers.length);
  const signatures = targets.map((t) => t.signature),
    start = performance.now();
  await Promise.all(
    targets.map(async (t) =>
      assert.equal(
        await rpc.call("sendTransaction", [
          t.wire,
          { encoding: "base64", skipPreflight: true, maxRetries: 0 },
        ]),
        t.signature,
      ),
    ),
  );
  const statuses = await eventually(
    () => rpc.call("getSignatureStatuses", [signatures]),
    (r) =>
      r.value.every(
        (s: { confirmationStatus: string } | null) =>
          s && ["confirmed", "finalized"].includes(s.confirmationStatus),
      ),
    "confirm native preparation wave",
    60000,
  );
  const elapsedMs = performance.now() - start;
  await eventually(
    () => rpc.call("getSignatureStatuses", [signatures]),
    (r) =>
      r.value.every(
        (s: { confirmationStatus: string } | null) =>
          s?.confirmationStatus === "finalized",
      ),
    "finalize native preparation wave",
    60000,
  );
  const trace = new Map(
    signatures.map((signature) => [
      signature,
      [] as { us: number; stage: string; worker: number }[],
    ]),
  );
  for (const line of readFileSync(process.env.RIVALT_AGAVE_QUEUE_TRACE!, "utf8")
    .trim()
    .split("\n")) {
    const [us, stage, , sig, worker] = line.trim().split(/\s+/);
    trace.get(sig)?.push({ us: Number(us), stage, worker: Number(worker) });
  }
  const rows = await Promise.all(
    targets.map(async (t, i) => {
      const history = await rpc.call("getTransaction", [
        t.signature,
        {
          encoding: "json",
          commitment: "finalized",
          maxSupportedTransactionVersion: 0,
        },
      ]);
      assert.equal(history.transaction.signatures[0], t.signature);
      assert.deepEqual(history.meta.err, statuses.value[i].err);
      const ok = history.meta.err === null;
      if (!ok) {
        assert.equal(distribution, "same-page");
        assert.deepEqual(history.meta.err.InstructionError[1], { Custom: 0 });
        assert(
          history.meta.logMessages.some((l: string) =>
            l.includes("already in use"),
          ),
        );
      }
      const events = trace.get(t.signature)!;
      for (const stage of ["admitted", "assigned", "worker"])
        assert(
          events.some((e) => e.stage === stage),
          stage + " " + t.signature,
        );
      return {
        ...t,
        ok,
        slot: history.slot,
        cu: history.meta.computeUnitsConsumed,
        err: history.meta.err,
        events,
      };
    }),
  );
  const successful = rows.filter((r) => r.ok).length;
  assert.equal(successful, distribution === "same-page" ? 1 : 32);
  const physical = new Map(targets.map((t) => [t.page, t]));
  const rents = new Set<number>();
  for (const t of physical.values()) {
    const account = await rpc.call("getAccountInfo", [
      t.page,
      { commitment: "finalized", encoding: "base64" },
    ]);
    assert.equal(account.value.owner, v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS);
    const raw = Buffer.from(account.value.data[0], "base64"),
      page = v.getRiskTickPageDecoder().decode(raw);
    assert.deepEqual(
      [page.market, page.shard, page.pageId, page.incarnation, page.occupied],
      [market, t.shard, t.index, 1n, 0n],
    );
    assert(raw.subarray(-64 * 60).every((b) => b === 0));
    rents.add(account.value.lamports);
    const leaf = v.getRiskDirectoryDecoder().decode((await h.read(t.leaf))!);
    assert(leaf.allocated & (1n << t.index));
  }
  assert.equal(rents.size, 1);
  const workers = new Set(
    rows.flatMap((r) =>
      r.events.filter((e) => e.stage === "assigned").map((e) => e.worker),
    ),
  );
  const assignments = rows.map(
    (r) => r.events.filter((e) => e.stage === "assigned").length,
  );
  const waits = rows
    .map(
      (r) =>
        r.events.find((e) => e.stage === "assigned")!.us -
        r.events.find((e) => e.stage === "admitted")!.us,
    )
    .sort((a, b) => a - b);
  const report = {
    market,
    shards,
    distribution,
    offered: rows.length,
    successful,
    elapsedMs,
    confirmedPerSecond: (successful * 1000) / elapsedMs,
    distinctLeaves: new Set(rows.map((r) => r.leaf)).size,
    assignedWorkers: workers.size,
    reassignments: assignments.reduce((sum, n) => sum + n - 1, 0),
    clientRetries: 0,
    medianAdmitToAssignUs: waits[Math.floor(waits.length / 2)],
    wireBytes: rows[0].wireBytes,
    accounts: rows[0].keys,
    writable: rows[0].writable.length,
    loaded: [
      Math.min(...rows.map((r) => r.loaded)),
      Math.max(...rows.map((r) => r.loaded)),
    ],
    cu: [
      Math.min(...rows.filter((r) => r.ok).map((r) => r.cu)),
      Math.max(...rows.filter((r) => r.ok).map((r) => r.cu)),
    ],
    rentPerPage: [...rents][0],
  };
  write("wave-" + market + "-" + distribution + ".json", { report, rows });
  reports.push(report);
  write("page-scheduler.json", reports);
  console.log(JSON.stringify(report));
}
try {
  // The RPC health endpoint becomes live before the first rooted bank on a fresh Agave ledger.
  await eventually(
    () => rpc.call("getSlot", [{ commitment: "finalized" }]),
    (slot) => slot > 1,
    "first finalized native bank",
    60000,
  );
  await h.send("fund local governance", [
    getTransferSolInstruction({
      source: payer,
      destination: governance.address,
      amount: 1_000_000_000n,
    }),
  ]);
  for (let i = 0; i < payers.length; i += 8)
    await h.send(
      "fund independent payers " + i,
      payers.slice(i, i + 8).map((k) =>
        getTransferSolInstruction({
          source: payer,
          destination: k.address,
          amount: 1_000_000_000n,
        }),
      ),
    );
  await h.send(
    "initialize test mint and fresh domain",
    [
      getCreateAccountInstruction({
        payer,
        newAccount: mint,
        lamports: await h.rent(82),
        space: 82n,
        programAddress: TOKEN_PROGRAM_ADDRESS,
      }),
      getInitializeMint2Instruction({
        mint: mint.address,
        decimals: 6,
        mintAuthority: payer.address,
      }),
      v.getInitializeProtocolInstruction({ governance, protocol }),
      v.getInitializeDomainInstruction({
        governance,
        protocol,
        mint: mint.address,
        domain,
        vaultAuthority,
        vault,
        ledger,
        id: 0,
      }),
    ],
    [mint, governance],
  );
  const counts = [1, 4, 8, 16, 32];
  for (const [id, shards] of counts.entries()) {
    const market = await pda("market", u32(id)),
      marketState = await pda("mstate", u32(id)),
      layout = await pda("risk_layout", u32(id));
    await h.send(
      "list market and create immutable layout " + shards,
      [
        v.getListMarketInstruction({
          governance,
          protocol,
          domain,
          market,
          marketState,
          id,
          crossEligible: 0,
        }),
        v.getConfigureRiskLayoutInstruction({
          governance,
          protocol,
          market,
          layout,
          shards,
          tickWidth: 1000000n,
          cohortBaseCap: 1000n,
        }),
      ],
      [governance],
    );
    const leaves: Address[] = [];
    for (let first = 0; first < shards; first += 4) {
      await Promise.all(
        Array.from({ length: Math.min(4, shards - first) }, async (_, n) => {
          const shard = first + n,
            path = await riskDirectoryPath({
              market: id,
              shard,
              side: "long",
              index: 0n,
            });
          const ix = [
            v.getPrepareDirectoryRootInstruction({
              payer,
              layout,
              node: path[0].address,
              side: 0,
              shard,
            }),
            ...path.slice(1).map((node, i) =>
              v.getPrepareDirectoryChildInstruction({
                payer,
                parent: path[i].address,
                node: node.address,
                level: node.level,
                prefix: node.prefix,
              }),
            ),
          ];
          for (let i = 0; i < ix.length; i += 4)
            await h.send(["path", id, shard, i].join(" "), ix.slice(i, i + 4));
          leaves[shard] = path[10].address;
        }),
      );
    }
    await flush();
    await runWave(id, shards, "one-leaf", leaves);
    await runWave(id, shards, "striped", leaves);
    if (shards === 32) await runWave(id, shards, "same-page", leaves);
  }
} finally {
  try {
    await flush();
  } finally {
    ws.close();
  }
}
