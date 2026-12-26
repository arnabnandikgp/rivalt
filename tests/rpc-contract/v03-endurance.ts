/** Local signed custody and projection endurance, following the application fixture.
 * Every minute is a real interval. A short run is a rehearsal only. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { appendFileSync, mkdirSync, readFileSync, statfsSync, writeFileSync } from "node:fs";
import { setTimeout as delay } from "node:timers/promises";
import { getAddressEncoder, getProgramDerivedAddress, getU32Encoder, type Address } from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { getTokenDecoder } from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import { getV03MarginDecoder } from "@rivalt/sdk/v03-preparation";
import { projectRound } from "../../packages/indexer/test/endurance-store.js";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";
import { clearingSchema } from "./v03-profile.js";

const run = process.env.RIVALT_RUN_DIR!, minutes = Number(process.env.RIVALT_ENDURANCE_MINUTES);
assert(run.startsWith(".local/") && !run.includes("..") && clearingSchema === 6);
assert(Number.isInteger(minutes) && minutes >= 1 && minutes <= 1440);
const dir = run + "/endurance";
mkdirSync(dir);
const load = (path: string) => JSON.parse(readFileSync(path, "utf8"));
const ids = load(run + "/custody.json").identities;
const owner = await Keypair.fromSeed(createHash("sha256").update("rivalt/v0.3/local-only/custody-owner").digest());
assert.equal(owner.address, ids.owner);
const programAddress = v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
const zero = new Uint8Array(2);
const pda = async (...seeds: Parameters<typeof getProgramDerivedAddress>[0]["seeds"]) =>
  (await getProgramDerivedAddress({ programAddress, seeds }))[0];
const id = 900007;
const ledger = await pda("cash", zero, zero);
const vaultAuthority = await pda("vault_auth", zero, zero);
const margin = await pda("margin", getAddressEncoder().encode(owner.address), getU32Encoder().encode(id));
const domain: Address = ids.domain, wallet: Address = ids.wallet, vault: Address = ids.vault;
const digest = (path: string) => createHash("sha256").update(readFileSync(path)).digest("hex");
const elf = digest(process.env.RIVALT_V03_ELF!);
const start = performance.now(), wallStart = Date.now();
let genesis: string | undefined;
let baseline: bigint[] | undefined;
let lastSlot = -1, maximum = 0, lowestFree = Infinity;
const times: number[] = [];
const date = () => new Date().toISOString();
for (let tick = 0; tick <= minutes; tick++) {
  const scheduled = tick * 60_000;
  while (performance.now() - start < scheduled)
    await delay(Math.ceil(scheduled - performance.now() + start));
  const begin = performance.now();
  const skew = Math.abs(Date.now() - wallStart - scheduled);
  assert(skew < 30_000 && begin - start - scheduled < 30_000, "missed wall-clock checkpoint");
  const disk = statfsSync(dir);
  const free = disk.bavail * disk.bsize;
  lowestFree = Math.min(lowestFree, free);
  assert(free >= 2 ** 31, "less than 2 GiB free");
  assert.equal(digest(process.env.RIVALT_V03_ELF!), elf);
  const batch = dir + "/minute-" + tick;
  mkdirSync(batch);
  const main = await openCanonicalRpcHarness(process.env.RIVALT_RPC_URL!, process.env.RIVALT_WS_URL!, batch);
  const { h, ws, rpc } = main;
  try {
    const bank = await rpc.call("getGenesisHash");
    genesis ??= bank;
    assert.equal(bank, genesis);
    const bytes = async (k: Address) => { const data = await h.read(k); assert(data); return data; };
    const mint = v.getDomainDecoder().decode(await bytes(domain)).mint;
    if (tick === 0) await h.send("open endurance margin", [
      v.getCreateMarginInstruction({ domain, owner, margin, id, mode: 0 }),
    ], [owner]);
    const amounts = async () => {
      const active = v.getCashLedgerDecoder().decode(await bytes(ledger));
      const tokens = getTokenDecoder().decode(await bytes(vault)).amount;
      assert(tokens >= active.activeAtoms + active.feeAtoms + active.settlementAtoms);
      return [getTokenDecoder().decode(await bytes(wallet)).amount, tokens, active.activeAtoms,
        getV03MarginDecoder(clearingSchema).decode(await bytes(margin)).cash,
        active.feeAtoms, active.settlementAtoms];
    };
    const before = await amounts();
    baseline ??= before;
    assert.deepEqual(before, baseline);
    assert.equal(before[3], 0n);
    const amount = BigInt(1 + tick % 7);
    const args = { domain, owner, margin, ledger, vault, vaultAuthority, mint, wallet, amount };
    await h.send("deposit", [v.getDepositInstruction(args)], [owner]);
    assert.deepEqual(await amounts(), [before[0]-amount, before[1]+amount, before[2]+amount,
      amount, before[4], before[5]]);
    await h.send("withdraw", [v.getWithdrawInstruction(args)], [owner]);
    await main.flush();
    assert.deepEqual(await amounts(), before);
    lastSlot = await projectRound(tick, batch, main.checks, amount, lastSlot,
      { owner: owner.address, domain, margin, wallet });
    const ms = Math.round(performance.now()-begin);
    assert(ms < 60_000, "overrun");
    times.push(ms);
    maximum = Math.max(maximum,ms);
    appendFileSync(dir + "/progress.jsonl", JSON.stringify({ tick, at: date(), lastSlot, ms, free, skew })+"\n");
    console.log("endurance", tick, minutes, ms);
  } finally { ws.close(); }
}
times.sort((a,b)=>a-b);
const elapsed = performance.now()-start;
assert(elapsed >= minutes*60_000);
writeFileSync(dir+"/result.json", JSON.stringify({ completed24h:minutes===1440, minutes, elapsed,
  wallStart, wallEnd:Date.now(), genesis, elf, lowestFree, maximum, p95: times[Math.ceil(times.length*.95)-1],
  cycles:times.length, finalizedMovements:2*times.length }, null, 2)+"\n", { flag:"wx" });
