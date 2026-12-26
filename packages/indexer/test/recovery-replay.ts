import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { recoveryHistory } from "../src/recovery.js";

const path = process.argv[2];
const get = (file: string) => JSON.parse(readFileSync(path + "/" + file, "utf8"));
const { arm } = get("r05.json");
const receipts = readdirSync(path).filter(x => /^transaction-\d+\.json$/.test(x))
  .sort((a, b) => a.localeCompare(b, "en", { numeric: true })).map(get);
const states = recoveryHistory([...receipts, ...receipts]);
assert.equal(states.size, 1);
const [state] = states.values();
assert.equal(state.epoch, arm === "resume" ? 2n : 1n);
assert.equal(state.revision, arm === "resume" ? 4n : arm === "insurance" ? 3n : 2n);
assert.equal(state.status, arm === "insurance" ? "escalated" : "pending");
assert.equal(state.paidUnits, (arm === "resume" ? 110n : 100n) * 10n ** 12n);
console.log(arm, receipts.length, state.status, String(state.paidUnits));
