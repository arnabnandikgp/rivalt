import { expect, it } from "vitest";
import { readyWave, type Original } from "./ready.js";
const task = (id: string, deadline: number, ...requires: string[]) => ({ id, deadline, requires });
const row = (id: string, writes: string[] = [], reads: string[] = []): Original =>
  ({ id, status:"pending", held:false, due:true, writes, reads });

it("propagates urgency through prerequisites and keeps independent withdrawals ready", () => {
  const tasks = [task("take",1,"mark"),task("mark",80,"report"),task("report",90),
    task("blocked",2,"missing"),task("withdraw",11),task("trade",8)];
  const rows = [row("take"),row("mark"),row("report",["feed"]),row("blocked"),
    row("withdraw",["wallet"]),row("trade",["risk"],["feed"])];
  expect(readyWave(tasks, rows)).toEqual(["report","withdraw"]);
  rows[2].status = "finalized";
  expect(readyWave(tasks, rows)).toEqual(["mark","trade"]);
  rows[1].status = "failed";
  expect(readyWave(tasks, rows)).toEqual(["trade","withdraw"]);
  rows[1].status = "finalized";
  expect(readyWave(tasks, rows)).toEqual(["take","trade"]);
});
it("observes a held original first and cannot infer finality from expiry or confirmation", () => {
  const tasks = [task("old",15,"lost"),task("new",1,"lost"),task("other",20)];
  for (const status of ["expired-unexecuted","confirmed","failed","unresolved"]) {
    const held = {...row("old"), held:true};
    expect(readyWave(tasks,[held,row("new"),row("other"),{...row("lost"),status}]))
      .toEqual(["old","other"]);
  }
});
it("refuses cyclic or duplicate plans before dispatch", () => {
  expect(() => readyWave([task("x",2,"y"),task("y",1,"x")],[])).toThrow();
  expect(() => readyWave([task("x",1),task("x",3)],[])).toThrow();
});
