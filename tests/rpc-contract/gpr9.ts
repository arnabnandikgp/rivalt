/** GPR9 disposable bank. Rebuild keeper inputs from committed accounts. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { AccountRole, type Address, type Instruction } from "@solana/kit";
import { getV03MarketRiskEntryDecoder } from "@rivalt/sdk/v03-preparation";
import { marketFeeCounters } from "@rivalt/sdk/unified-execution";
import { getV03IsolatedDecoder } from "./gpr3-layout.js";
import { quoteUnits } from "./v03-profile.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";
import type { MarketFixture } from "./v03-takeover-fixture.js";

const read = (address: Address) => ({ address, role: AccountRole.READONLY });
const write = (address: Address) => ({ address, role: AccountRole.WRITABLE });
type Snapshot = () => Promise<unknown>;

export async function makeGate(
  c: SettlementHarness,
  f: MarketFixture,
  base: Instruction,
  pages: Address[],
  prior: Address,
  wave: { g2: Address; cross: Address },
  unresolved?: Address,
) {
  const { market, marketState, risk, layout } = f.input(f.A);
  const counters = await marketFeeCounters(market);
  const state = async () =>
    getV03MarketRiskEntryDecoder(7).decode(await c.read(risk));
  const build = async () => {
    const s = await state();
    const data = Buffer.alloc(24);
    createHash("sha256")
      .update("global:reconcile_wave")
      .digest()
      .copy(data, 0, 0, 8);
    data.writeBigUInt64LE(s.riskPolicyVersion, 8);
    data.writeBigUInt64LE(s.sequence, 16);
    return {
      programAddress: base.programAddress,
      data,
      accounts: [
        ...base.accounts!.slice(0, -2),
        read(marketState),
        write(risk),
        read(layout),
        read(wave.g2),
        read(prior),
        read(wave.cross),
        ...(unresolved ? [read(unresolved)] : []),
        ...[...counters, c.marketState, c.risk, ...pages].map(read),
      ],
    };
  };
  const held = async () => {
    const old = await state();
    assert.equal(old.settlementStatus, 1);
    await f.send("premature reopening", [await build()], [], 6020);
    assert.deepEqual(await state(), old);
  };
  const progress = async (
    ix: Instruction[],
    topup: (n: bigint) => Instruction,
    amounts: bigint[],
    snapshot: Snapshot,
  ) => {
    // Reconstruct the next task from the confirmed case, even when the
    // previous keeper did not save its local position in this work list.
    const cursor = async () => {
      const b = Buffer.from(await c.read(wave.g2));
      // Progress is followed by u64 + 2*i128 + receiver + GPR8 tail.
      return b.readUInt8(b.length - (1 + 8 + 32 + 32 + 132));
    };
    const dispatch = async (label: string, want: number) => {
      const i = await cursor();
      assert.equal(i, want);
      await f.send(label, [ix[i]]);
      assert.equal(await cursor(), i + 1);
    };
    await dispatch("resolve shard zero", 0);
    await held();
    const after = await snapshot();
    // Simulate a keeper with a stale prior read of the same receiver.
    const stale = Buffer.from(ix[1].data!);
    stale.writeBigUInt64LE(
      stale.readBigUInt64LE(stale.length - 8) - 1n,
      stale.length - 8,
    );
    await f.send(
      "reject stale receiver on continuation",
      [{ ...ix[1], data: stale }],
      [],
      6023,
    );
    assert.deepEqual(await snapshot(), after);
    await f.refresh(56n);
    await f.send("fund next at current mark", [topup(amounts[0])], [c.owner]);
    await dispatch("resolve shard one at new mark", 1);
    await held();
    const old = await build();
    await f.refresh(55n);
    await f.send("fund remaining receiver", [topup(amounts[1])], [c.owner]);
    const before = await snapshot();
    await f.send("rollback last step and stale gate", [ix[2], old], [], 6023);
    assert.deepEqual(await snapshot(), before);
    await dispatch("resolve first receiver", 2);
  };
  const finish = async (snapshot: Snapshot) => {
    assert.equal((await state()).settlementStatus, 1);
    const stale = await build();
    const tight = unresolved && process.env.RIVALT_GPR9 === "tight";
    if (unresolved) {
      await f.refresh(70n);
      await f.send("one long still has a deficit", [await build()], [], 6020);
      await f.refresh(78n);
      if (!tight)
        await f.send(
          "inconclusive mixed cell bounds",
          [await build()],
          [],
          6020,
        );
    } else {
      await f.refresh(40n);
      await f.send("new deficit prevents reopening", [await build()], [], 6020);
    }
    if (!tight) await f.refresh(96n);
    const old = await state(),
      before = await snapshot(),
      gate = await build();
    const omit = (key: Address) => ({
      ...gate,
      accounts: gate.accounts.filter((a) => a.address !== key),
    });
    await f.send("reject stale reopening", [stale], [], 6023);
    if (unresolved)
      await f.send("need recorded source", [omit(unresolved)], [], 6036);
    await f.send("need all counters", [omit(counters[2])], [], 6013);
    await f.send("need wallet peer price", [omit(c.risk)], [], 6027);
    await f.send("need surviving cells", [omit(pages[3])], [], 6022);
    await f.send("rollback reopening", [gate, gate], [], 6034);
    assert.deepEqual(await snapshot(), before);
    await f.send("reconcile and reopen", [gate]);
    const now = await state();
    assert.equal(now.settlementStatus, 0);
    assert.equal(now.riskPolicyVersion, old.riskPolicyVersion + 1n);
    assert.equal(now.sequence, old.sequence + 1n);
    await f.send("reject replay after reopening", [gate], [], 6034);
    assert.deepEqual(await state(), now);
    return {
      revision: old.riskPolicyVersion,
      next: now.riskPolicyVersion,
      sequence: now.sequence,
    };
  };
  const resume = async (n: bigint) => {
    // Before any deferred member writes. B reduces, the paid maker adds risk.
    const { B, maker } = f;
    const ip = async (k: Address) =>
      getV03IsolatedDecoder(7).decode(await c.read(k));
    const old = await ip(B.position),
      cash = (await ip(maker.position)).cash;
    const charge = (96n * n + 4999n) / 5000n;
    await f.reprice(96n);
    await f.send(
      "ordinary fill before member catchup",
      [await f.makeOrder(B, true, 96n, 96n * n + charge, n)],
      [B.signer],
    );
    const a = await ip(B.position),
      m = await ip(maker.position);
    assert.equal(m.core.q, -n);
    assert.equal(a.core.q, old.core.q + n);
    assert.equal(a.cash, old.cash - charge);
    assert.equal(m.cash, cash);
    assert.equal(
      a.core.trading,
      old.core.trading - 8n * n * quoteUnits.perAtom,
    );
    return {
      charge,
      maker: m.core.q,
      trader: a.core.q,
      trading: a.core.trading,
    };
  };
  return { held, progress, finish, resume };
}
