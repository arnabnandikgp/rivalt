import { expect, it, vi } from "vitest";
import type { Pool } from "pg";
import { Rpc } from "../../indexer/src/rpc.js";
import { LocalChain } from "../../local-demo/src/chain.js";
import { Queue, signedWire } from "./queue.js";

// Original from the pre-cutover local custody qualification. Public signed bytes only.
const original = {
  "signature": "3dKbA2mcj3zrJtbGjAJwQVVwBb1XY2jn3TdznvLfgBaPFVj2gruNUy8v2ntaBnva1kG83ELSK3hYp29ev1jatpf2",
  "wire": "AYNa/IVkel5i6yzRLdmdLJ2g9fNlqctCCc3daK6tlzuqWSrY30LCQcFt1q+R4goI9CUg2DUqNT6BeoLivhiMMQGAAQACBiWljMffWQihlcPenPxM2dzhdgtN3BmlJtv5aX2rFJIcmTuyhi4U+5epb1boD88TJGn7xs0oMPadO/Zg5IPszc0l1/MwQ8ww11DTD9fwKmh/8x6+uRccvg8iaKc+K913CIDBo7JJ7nmf4RDSZ2yfHBCYELiKDu+e0VUmFqjEHqhdAwZGb+UhFzL/7K26csOb57yM5bvF9xJrLEObOkAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAaGhZ04yAqXIUgYQWkX4L+PyhV+Rk+YzP0P+p34RRH1BgQABQKAGgYABAAFBAAAgAAEAAkDAAAAAAAAAAAFAgABDAIAAAAAwusLAAAAAAUCAAIMAgAAAADC6wsAAAAABQIAAwwCAAAAAMLrCwAAAAAA",
  "blockhash": "SURFNETxSAFEHASHxxxxxxxxxxxxxxxxxxxxxxxx2d2"
};

it("rejects pre-cutover bytes at ingress and observes a saved browser signature without sending", async () => {
  expect(() => signedWire(original.wire)).toThrow("Unsupported transaction version");
  const chain = new LocalChain();
  const rpc = vi.spyOn(chain.rpc, "call").mockResolvedValue({
    value: [{ confirmationStatus: "finalized", err: null }],
  });
  await expect(chain.confirmOriginal(original)).resolves.toBe(original.signature);
  expect(rpc.mock.calls.map(([method]) => method)).toEqual(["getSignatureStatuses"]);
  await expect(chain.confirmOriginal({ ...original, signature: "wrong" })).rejects.toThrow("disagree");
});

it("reconciles an older keeper original without broadcasting even while its blockhash is valid", async () => {
  const row = { ...original, request_id: "old", status: "pending", blockhash: original.blockhash };
  const updates: unknown[][] = [];
  const client = {
    async query(sql: string, args: unknown[] = []) {
      if (sql.includes("AS acquired")) return { rows: [{ acquired: true }] };
      if (sql.startsWith("SELECT * FROM service_intents")) return { rows: [row] };
      if (sql.startsWith("UPDATE service_intents SET status=")) updates.push(args);
      return { rows: [] };
    },
    release() {},
  };
  const rpc = new Rpc("http://127.0.0.1:1");
  let landed = false;
  const calls = vi.spyOn(rpc, "call").mockImplementation(async method => {
    if (method === "isBlockhashValid") return { context: { slot: 17 }, value: true };
    if (method === "getSignatureStatuses") return { value: [landed ? { confirmationStatus: "finalized", err: null } : null] };
    if (method === "getTransaction") return {
      slot: 18, meta: { err: null, fee: 5000 }, transaction: { signatures: [row.signature] },
    };
    throw Error("Unexpected RPC " + method);
  });
  const queue = new Queue({ pool: { connect: async () => client } as unknown as Pool, runId: "cutover" }, rpc);
  await queue.step(row.request_id);
  expect(updates.at(-1)?.[2]).toBe("unresolved");
  landed = true;
  await queue.step(row.request_id);
  expect(updates.at(-1)?.[2]).toBe("finalized");
  expect(calls.mock.calls.map(([method]) => method)).toEqual([
    "isBlockhashValid", "getSignatureStatuses", "isBlockhashValid", "getSignatureStatuses", "getTransaction",
  ]);
});
