/** Replay native read/write sets through the service's pure dispatch planner. */
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { readyWave, type Original } from "../packages/services/src/ready.js";

const batches: Original[][] = JSON.parse(readFileSync(0, "utf8"));
const report = batches.map(batch => {
  const plan = batch.map(({ id }, deadline) => ({ id, deadline, requires: [] }));
  const independent = [];
  for (let i = 0; i < batch.length; ++i) for (let j = i + 1; j < batch.length; ++j) {
    const choice = readyWave([plan[i], plan[j]], [batch[i], batch[j]]);
    assert.equal(choice[0], batch[i].id);
    if (choice.length === 2) independent.push([i,j]);
  }
  const widths = [];
  for (let left = batch.length; left > 0;) {
    const choice = readyWave(plan, batch);
    assert(choice.length && choice.length <= 2);
    widths.push(choice.length);
    for (const id of choice) batch.find(r => r.id === id)!.status = "finalized";
    left -= choice.length;
  }
  return { independent, widths };
});
process.stdout.write(JSON.stringify(report));
