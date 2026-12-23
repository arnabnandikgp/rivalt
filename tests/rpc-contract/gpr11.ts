/** Move one real atom from the later short to its free margin on the same page. */
import assert from "node:assert/strict";
import { type Address } from "@solana/kit";
import { getV03MarginDecoder } from "@rivalt/sdk/v03-preparation";
import * as v from "@rivalt/sdk/v03";
import { withWithdrawalAccounts } from "@rivalt/sdk/v03-execution";
import { getV03IsolatedDecoder } from "./gpr3-layout.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import type { MarketFixture } from "./v03-takeover-fixture.js";

export async function release(
  c: SettlementHarness,
  f: MarketFixture,
  pages: Address[],
) {
  const { B, id, send } = f;
  const { marketState, risk, layout } = f.input(f.A);
  const source = pages[2 + B.shard];
  const balances = async () => [
    getV03IsolatedDecoder(7).decode(await c.read(B.position)).cash,
    getV03MarginDecoder(7).decode(await c.read(B.margin)).cash,
  ];
  const [cash, free] = await balances();
  const bytes = Buffer.from(await c.read(source));
  const page = () => c.read(source).then((x) => Buffer.from(x));
  const revision = (b: Buffer) => b.readBigUInt64LE(b.length - 8);
  const release = withWithdrawalAccounts(
    v.getReleasePositionCashInstruction({
      owner: B.signer,
      domain: c.domain,
      margin: B.margin,
      position: B.position,
      layout,
      record: B.record,
      ledger: c.ledger,
      amount: 1n,
    }),
    [{ id, state: marketState, risk }],
    [source],
  );
  await send("same page cash release", [release], [B.signer]);
  assert.deepEqual(await balances(), [cash - 1n, free + 1n]);
  const next = await page();
  assert.equal(revision(next), revision(bytes) + 1n);
  return { source, cash, free, from: revision(bytes), to: revision(next) };
}
