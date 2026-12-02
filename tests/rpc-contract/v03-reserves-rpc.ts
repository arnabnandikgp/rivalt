import { clearingSchema } from "./v03-profile.js";
/** Finance insurance with real SPL transfers. The domain and each market reconcile independently. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import {
  getAddressEncoder,
  getProgramDerivedAddress,
  address,
  type Address,
  type ReadonlyUint8Array,
  type Instruction,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import {
  getTokenDecoder,
  getTransferCheckedInstruction,
} from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";
import type { ExpectedInstructionError } from "./instruction-errors.js";

const parent = process.env.RIVALT_RUN_DIR!,
  dir = parent + "/reserves";
mkdirSync(dir);
const { identities } = JSON.parse(
  readFileSync(parent + "/custody.json", "utf8"),
);
const domain = address(identities.domain),
  vault = address(identities.vault),
  source = address(identities.wallet);
const actor = (name: string) =>
  Keypair.fromSeed(
    createHash("sha256")
      .update("rivalt/v0.3/local-only/" + name)
      .digest(),
  );
const governance = await actor("governance"),
  funder = await actor("custody-owner"),
  mint = (await actor("mint")).address;
const enc = getAddressEncoder(),
  pda = async (...seeds: (string | ReadonlyUint8Array)[]) =>
    (
      await getProgramDerivedAddress({
        programAddress: v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
        seeds,
      })
    )[0];
const protocol = await pda("cfg"),
  zero = new Uint8Array(2),
  ledger = await pda("cash", zero, zero);
const markets = await Promise.all(
  [0, 1].map(async (id) => {
    const mid = Uint8Array.of(id, 0, 0, 0);
    return {
      market: await pda("market", mid),
      insurance: await pda("ins", mid),
      insuranceAuthority: await pda("ins_auth", mid),
      insuranceVault: await pda("ins_vault", mid, enc.encode(mint)),
      fees: await pda("fee", mid, zero),
      settlement: await pda("settle", mid, zero),
    };
  }),
);
const [btc, eth] = markets;
const { h, rpc, checks, flush, ws } = await openCanonicalRpcHarness(
  process.env.RIVALT_RPC_URL!,
  process.env.RIVALT_WS_URL!,
  dir,
  { instructionConformance: () => false, deferFinality: true },
);
const raw = async (k: Address) => {
  const b = await h.read(k);
  assert(b, k);
  return b;
};
const token = async (k: Address) =>
  getTokenDecoder().decode(await raw(k)).amount;
const insurance = async (k: Address) =>
  v.getMarketInsuranceDecoder().decode(await raw(k));
const tracked = [
  vault,
  source,
  ledger,
  ...markets.flatMap((x) => [
    x.insurance,
    x.insuranceVault,
    x.fees,
    x.settlement,
  ]),
];
async function send(
  label: string,
  ix: Instruction[],
  signers: Keypair[],
  err?: ExpectedInstructionError,
) {
  const snapshot = () => Promise.all(tracked.map((k) => h.read(k)));
  const before = err === undefined ? null : await snapshot();
  await h.send(label, ix, signers, err);
  if (before) assert.deepEqual(await snapshot(), before);
}
try {
  const started = performance.now(),
    oldVault = await token(vault),
    oldWallet = await token(source),
    oldLedger = await raw(ledger);
  const cl = v.getCashLedgerDecoder().decode(oldLedger);
  assert.equal(cl.version, clearingSchema === 5 ? 6 : clearingSchema + 2);
  assert.equal(cl.feeAtoms, 0n);
  for (const m of markets)
    await send(
      "initialize physical insurance and fee lane " + m.market,
      [
        v.getInitializeMarketReservesInstruction({
          governance,
          protocol,
          domain,
          mint,
          ...m,
        }),
      ],
      [governance],
    );
  for (const m of markets) {
    assert.equal((await insurance(m.insurance)).funded, 0n);
    assert.equal(await token(m.insuranceVault), 0n);
  }
  const top = (m: typeof btc, amount: bigint) =>
    v.getTopUpInsuranceInstruction({
      funder,
      source,
      domain,
      mint,
      ...m,
      amount,
    });
  await send("refuse zero funding", [top(btc, 0n)], [funder], 6013);
  await send(
    "refuse cross-market insurance substitution",
    [
      v.getTopUpInsuranceInstruction({
        ...btc,
        funder,
        domain,
        source,
        mint,
        insuranceVault: eth.insuranceVault,
        amount: 25n,
      }),
    ],
    [funder],
    "InvalidSeeds",
  );
  await send(
    "donate unallocated surplus outside insurance ledger",
    [
      getTransferCheckedInstruction({
        source,
        mint,
        destination: btc.insuranceVault,
        authority: funder,
        amount: 7n,
        decimals: 6,
      }),
    ],
    [funder],
  );
  assert.equal((await insurance(btc.insurance)).funded, 0n);
  await send(
    "rollback funded insurance and event",
    [top(btc, 41n), top(btc, 0n)],
    [funder],
    6013,
  );
  await send("fund BTC insurance from wallet", [top(btc, 41n)], [funder]);
  await send("fund ETH independent reserve", [top(eth, 13n)], [funder]);
  await send("add second real BTC top-up", [top(btc, 9n)], [funder]);
  const b = await insurance(btc.insurance),
    e = await insurance(eth.insurance);
  assert.deepEqual(
    [b.funded, b.sequence, e.funded, e.sequence],
    [50n, 3n, 13n, 2n],
  );
  assert.deepEqual(
    await Promise.all(
      [btc.insuranceVault, eth.insuranceVault, source, vault].map(token),
    ),
    [57n, 13n, oldWallet - 70n, oldVault],
  );
  assert.deepEqual(await raw(ledger), oldLedger);
  for (const m of markets) {
    const f = v.getFeeLaneDecoder().decode(await raw(m.fees));
    assert.deepEqual(
      [f.insuranceAtoms, f.protocolAtoms, f.insuranceCarry],
      [0n, 0n, 0],
    );
  }
  const confirmedElapsedMs = performance.now() - started;
  await flush();
  const storage = await Promise.all(
    [btc.insurance, btc.insuranceVault, btc.fees, ledger].map(async (key) => {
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
        stats: checks,
        confirmedElapsedMs,
        storage,
        funder: funder.address,
        markets: markets.map((m) => m.insuranceVault),
        final: [String(b.funded), String(e.funded)],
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
