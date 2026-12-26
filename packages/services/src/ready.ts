/** A complete per-round operational plan, separate from signed instructions.
 * Deadlines only rank work. They never authorize a send or replace an original. */
export type Priority = { id: string; deadline: number; requires: readonly string[] };
export type Original = {
  id: string; status: string; due: boolean; held: boolean;
  writes: readonly string[]; reads: readonly string[];
};

export function readyWave(plan: readonly Priority[], originals: readonly Original[]) {
  const nodes = new Map(plan.map(job => [job.id, job]));
  const rows = new Map(originals.map(row => [row.id, row]));
  if (plan.length > 256 || nodes.size !== plan.length || rows.size !== originals.length ||
    plan.some(j => !j.id || !Number.isSafeInteger(j.deadline) || j.deadline < 0 ||
      j.requires.length > 256 || new Set(j.requires).size !== j.requires.length))
    throw Error("Invalid work plan");
  const rank = new Map<string, number>();
  const path = new Set<string>();
  function propagate(id: string, deadline: number) {
    if (path.has(id)) throw Error("Dependency cycle");
    const job = nodes.get(id);
    if (!job || (rank.get(id) ?? Infinity) <= deadline) return;
    path.add(id);
    rank.set(id, deadline);
    for (const before of job.requires) propagate(before, deadline);
    path.delete(id);
  }
  for (const j of plan) propagate(j.id, j.deadline);
  const eligible = plan.filter(j => {
    const row = rows.get(j.id);
    return row?.due && ["pending","unresolved"].includes(row.status) &&
      (row.held || j.requires.every(k => rows.get(k)?.status === "finalized"));
  });
  eligible.sort((x,y) => Number(rows.get(y.id)!.held) - Number(rows.get(x.id)!.held) ||
    rank.get(x.id)! - rank.get(y.id)! || x.id.localeCompare(y.id));
  const ids: string[] = [];
  const writes = new Set<string>(), all = new Set<string>();
  for (const j of eligible) {
    const row = rows.get(j.id)!;
    if (row.writes.some(k => all.has(k)) || row.reads.some(k => writes.has(k))) continue;
    ids.push(j.id);
    for (const k of row.writes) { writes.add(k); all.add(k); }
    for (const k of row.reads) all.add(k);
    if (ids.length === 2) break;
  }
  return ids;
}
