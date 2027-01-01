/** Signed schema-7 cancellation inputs. The Python reference receives the original
 * bytes of every instruction account. The optional second program sees the
 * same message, blockhash, payer and starting bank on both attempts. */
import { createHash } from "node:crypto";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import {
  getAddressDecoder,
  getAddressEncoder,
  getProgramDerivedAddress,
  getTransactionDecoder,
  getCompiledTransactionMessageDecoder,
  lamports,
  type Address,
  type Instruction,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { FailedTransactionMetadata, LiteSVM } from "litesvm";
import * as c from "@rivalt/sdk/unified";
import { signCanonicalInstructions } from "@rivalt/sdk";
import { fundLocalWallet } from "./local-sol.js";
import { svmInstructionError } from "./instruction-errors.js";

const clearing = c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
const elf = readFileSync(process.argv[2] + "/rivalt_v03_clearing.so");
const corrected = process.argv[3] === "--correction";
const digest = createHash("sha256").update(elf).digest("hex");
if (corrected) {
  // Separate control for the isolated Rust correction at 9958e4c0.
  assert.equal(
    digest,
    "2c3d8b0c1919075c399898289ff386bbfad93caf3b7051c02c3c9ad37eaf2743",
  );
} else {
  assert(
    readFileSync("onchain-lean/pilots/rust.sha256", "utf8")
      .split("\n")
      .includes(digest + "  rivalt_v03_clearing.so"),
  );
}
const second = process.argv[corrected ? 4 : 3];
const candidate = second ? readFileSync(second) : undefined;
if (candidate) {
  const name = corrected ? "corrected.so" : "entry.so";
  const hash = createHash("sha256").update(candidate).digest("hex");
  assert(
    readFileSync("onchain-lean/audit/cancel.sha256", "utf8")
      .split("\n")
      .includes(hash + "  " + name),
    "The comparison program must match the selected cancellation policy",
  );
}
const [payer, owner, delegate, third, retry] = await Promise.all(
  [71, 72, 73, 74, 75].map((n) => Keypair.fromSeed(new Uint8Array(32).fill(n))),
);
const zero = getAddressDecoder().decode(new Uint8Array(32));
const bytes = (key: Address) =>
  Uint8Array.from(getAddressEncoder().encode(key));
const pda = (...seeds: (string | Uint8Array)[]) =>
  getProgramDerivedAddress({ programAddress: clearing, seeds });
const pad = (data: ArrayLike<number>, n: number) => {
  const out = Buffer.alloc(n);
  out.set(data);
  return out;
};
const target = 19;
const marketId = Uint8Array.of(target, 0, 0, 0);
const [domain, db] = await pda("domain", Uint8Array.of(0, 0));
const [market, mb] = await pda("market", marketId);
const [layout, lb] = await pda("risk_layout", marketId);
const [state, sb] = await pda("mstate", marketId);
const [risk, rb] = await pda("risk_snap", Uint8Array.of(0, 0), marketId);
const [margin, bump] = await pda(
  "margin",
  bytes(owner.address),
  Uint8Array.of(1, 0, 0, 0),
);
const [position, pb] = await pda(
  "iso",
  bytes(margin),
  marketId,
  Uint8Array.of(0, 0),
);
const [tick, tb] = await pda(
  "tick",
  marketId,
  Uint8Array.of(0),
  Uint8Array.of(0, 0),
  new Uint8Array(8),
);
const now = 10000n;
const revision = 5n,
  id = 64n;
const terms = {
  explicit: false,
  partial: false,
  reduceOnly: true,
  limitPrice: 99000000n,
  trigger: 0,
  triggerPrice: 0n,
};
const encode = (data: ArrayLike<number>) =>
  Buffer.from(data).toString("base64");
const max = (1n << 64n) - 1n;
type Case = {
  name: string;
  actor?: typeof owner;
  flags?: number;
  expired?: "slot" | "time";
  maintenance?: "healthy" | "breach";
  candidates?: number;
  width?: number;
  ordinal?: number;
  mark?: bigint;
};
const cases: Case[] = [
  ...Array.from({ length: 8 }, (_, flags) => ({
    name: "mask " + flags,
    actor: delegate,
    flags,
  })),
  { name: "grant boundary", actor: delegate, flags: 3 },
  { name: "order slot", actor: third, expired: "slot" },
  { name: "order time", actor: third, expired: "time" },
  // A long at 100 with 43 in cash has equity 3 at a price of 60.
  // At five percent maintenance that is exactly the cancellation boundary.
  { name: "equality", actor: third, maintenance: "breach", mark: 60000000n },
  {
    name: "just solvent",
    actor: third,
    maintenance: "healthy",
    mark: 60000001n,
  },
  { name: "healthy keeper", actor: third, maintenance: "healthy" },
  { name: "breach keeper", actor: third, maintenance: "breach" },
  { name: "owner" },
  { name: "old generation" },
  { name: "zero hold" },
  { name: "unspent risk" },
  { name: "stale revision" },
  { name: "last revision" },
  { name: "execution limit" },
  { name: "margin limit" },
  { name: "hold short" },
  { name: "extra witness" },
  { name: "appended arguments" },
  ...[0, 1, 2, 3].map((candidates) => ({
    name: "padding " + candidates,
    candidates,
  })),
];
const crossCases: Case[] = [
  ...Array.from({ length: 16 }, (_, width) => ({
    name: "width " + width,
    width,
    ordinal: Math.floor(width / 2),
  })),
  ...Array.from({ length: 16 }, (_, ordinal) => ({
    name: "full index " + ordinal,
    width: 16,
    ordinal,
  })),
  { name: "same market sibling" },
  { name: "slot short" },
  { name: "zero count" },
];
for (const profile of ["cross", "legacy", "packed"]) {
  const packed = profile === "packed";
  const isolated = profile !== "cross";
  const financial = isolated ? position : margin;
  const [record, eb] = await pda("exec", bytes(financial));
  const [order, ob] = packed
    ? await pda("orders_v1", bytes(margin), bytes(position), Uint8Array.of(0))
    : await pda(
        "resting",
        bytes(margin),
        Uint8Array.of(64, 0, 0, 0, 0, 0, 0, 0),
      );
  for (const t of isolated ? cases : [...cases, ...crossCases]) {
    const label = t.name,
      signer = t.actor ?? owner;
    const actualRevision = label === "last revision" ? max : revision;
    const cash = t.mark === undefined ? 39n : 43n;
    const reserve =
      label === "zero hold" || label === "hold short"
        ? 0n
        : label === "unspent risk"
          ? 4n
          : 1n;
    function bank(binary: Buffer) {
      const vm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
      vm.addProgram(clearing, binary);
      for (const actor of [payer, owner, delegate, third, retry])
        fundLocalWallet(vm, actor.address, lamports(500000000n));
      const clock = vm.getClock();
      clock.slot = now;
      clock.unixTimestamp = now;
      vm.setClock(clock);
      return vm;
    }
    const svm = bank(elf),
      lean = candidate ? bank(candidate) : undefined;
    function put(address: Address, contents: ArrayLike<number>) {
      const data = Uint8Array.from(contents),
        space = BigInt(data.length);
      for (const vm of lean ? [svm, lean] : [svm])
        vm.setAccount({
          address,
          programAddress: clearing,
          data: Uint8Array.from(data),
          space,
          executable: false,
          lamports: lamports(vm.minimumBalanceForRentExemption(space)),
        });
    }
    const rates = { initialBps: 1000, maintenanceBps: 500 };
    put(
      domain,
      c.getDomainEncoder().encode({
        version: 7,
        bump: db,
        id: 0,
        mint: owner.address,
        vault: third.address,
        vaultBump: 1,
        signerBump: 2,
        nextMarket: 40,
      }),
    );
    put(
      market,
      c.getMarketEncoder().encode({
        version: 7,
        bump: mb,
        domain,
        id: target,
        crossEligible: 1,
        riskFeed: delegate.address,
        ...rates,
      }),
    );
    put(
      layout,
      c.getRiskLayoutEncoder().encode({
        version: 7,
        bump: lb,
        domain,
        market: target,
        tickWidth: 1000000n,
        shards: 1,
        cohortBaseCap: 500n,
      }),
    );
    put(
      state,
      c
        .getMarketStateEncoder()
        .encode({ version: 7, bump: sb, market, revision: 5n, status: 2 }),
    );
    put(
      risk,
      c.getMarketRiskEntryEncoder().encode({
        version: 7,
        bump: rb,
        profile: 1,
        domain,
        market,
        marketId: target,
        source: delegate.address,
        sourceSequence: 3n,
        publishSlot: now,
        publishTime: now,
        price: t.mark ?? (t.maintenance === "breach" ? 50000000n : 100000000n),
        confidence: 0n,
        confidenceBps: 1,
        configRevision: 5n,
        ...rates,
        fundingIndex: 0n,
        fundingEpoch: 1n,
        nextFundingTime: now + 3600n,
        settlementStatus: 0,
        riskPolicyVersion: 1n,
        defaultEpoch: 0n,
        sequence: 4n,
        crossHolds: 0,
        isolatedDefault: false,
      }),
    );
    const slot = {
      market: target,
      q: 1n,
      basis: 100n * 10n ** 12n,
      checkpoint: 0n,
      trading: 0n,
      funding: 0n,
      generation: label === "old generation" ? 2n : 1n,
      reservations:
        label === "slot short"
          ? 0n
          : label === "same market sibling"
            ? reserve + 2n
            : reserve,
      openOrders:
        label === "zero count" ? 0 : label === "same market sibling" ? 2 : 1,
    };
    const mode = isolated ? 0 : 1;
    // Flat sibling markets still carry one reservation each. Only the
    // selected slot is allowed to change, including in a full margin.
    const slots = Array.from(
      { length: isolated ? 0 : (t.width ?? 1) },
      (_, i) => {
        const market = target + i - (t.ordinal ?? 0);
        return market === target
          ? slot
          : {
              ...slot,
              market,
              q: 0n,
              basis: 0n,
              reservations: 1n,
              openOrders: 1,
            };
      },
    );
    const parent = {
      version: 7,
      bump,
      domain,
      owner: owner.address,
      id: 1,
      mode,
      kind: 0,
      homeShard: 0,
      closed: 0,
      cash: isolated ? 0n : cash,
      reserved:
        label === "slot short"
          ? 1n
          : slots.reduce((a, b) => a + b.reservations, 0n),
      children: isolated ? 1 : 0,
      sequence: label === "margin limit" ? max : 3n,
      delegate: delegate.address,
      delegateExpiry: label === "grant boundary" ? now : now + 1n,
      delegateFlags: t.flags ?? 0,
      slots,
      liquidationSession: !isolated && t.maintenance ? 1n : 0n,
    };
    put(margin, pad(c.getMarginEncoder().encode(parent), 1698));
    const rec = {
      version: 7,
      bump: eb,
      financial,
      domain,
      cross: mode,
      market: isolated ? target : 0,
      shard: 0,
      indexed: isolated ? 2 : 0,
      side: 0,
      pageId: 0n,
      offset: 0,
      incarnation: 0n,
      cohortGeneration: 0n,
      sequence: label === "execution limit" ? max : 4n,
      orderNonce: 1n,
    };
    put(record, c.getExecutionRecordEncoder().encode(rec));
    const live = {
      version: 7,
      bump: ob,
      margin,
      id,
      financial,
      signer: owner.address,
      genesis: new Uint8Array(32).fill(7),
      signatureVersion: 7,
      market: target,
      buy: false,
      terms,
      allIn: 99000000n,
      expirySlot: now + (t.expired === "slot" ? 0n : 10n),
      expiryTime: now + (t.expired === "time" ? 0n : 10n),
      candidates: Array.from({ length: t.candidates ?? 1 }, (_, index) => ({
        id: index + 1,
        authorityEpoch: 1n,
        controlEpoch: 1n,
        shapeEpoch: 1n,
        depthEpoch: 1n,
        exactLots: 0n,
      })),
      generation: 1n,
      revision: actualRevision,
      placedLots: 1n,
      placedRisk: label === "unspent risk" ? 3n : 0n,
      remaining: 1n,
      risk: label === "unspent risk" ? 3n : 0n,
      feeLeft: label === "zero hold" ? 0n : 1n,
      status: 1,
    };
    const row = pad(c.getRestingOrderEncoder().encode(live), 390);
    if (t.candidates !== undefined) row.fill(0xa5, 258 + 44 * t.candidates);
    const ip = {
      version: 7,
      bump: pb,
      margin,
      subId: 0,
      closed: 0,
      cash,
      core: slot,
      fundedRemainder: 0n,
    };
    if (isolated) put(position, c.getIsolatedEncoder().encode(ip));
    if (packed) {
      const header = c.getOrderPageEncoder().encode({
        format: 1,
        bump: ob,
        margin,
        financial,
        payer: owner.address,
        number: 0,
        active: 1,
      });
      put(
        order,
        Buffer.concat([Buffer.from(header), row, Buffer.alloc(15 * 390)]),
      );
    } else put(order, row);
    if (isolated)
      put(
        tick,
        pad(
          c.getRiskTickPageEncoder().encode({
            version: 7,
            bump: tb,
            market: target,
            side: 0,
            shard: 0,
            pageId: 0n,
            incarnation: 1n,
            occupied: 0n,
          }),
          4393,
        ),
      );

    const args = {
      signer,
      domain,
      market,
      layout,
      margin,
      record,
      order,
      revision: label === "stale revision" ? revision - 1n : actualRevision,
      readonlyWitnesses: t.maintenance
        ? [state, risk]
        : label === "extra witness"
          ? [state]
          : [],
      writableWitnesses: isolated ? [position, tick] : [],
    };
    const original = packed
      ? c.getCancelPackedOrderInstruction({ ...args, id })
      : c.getCancelRestingOrderInstruction(args);
    const ix: Instruction =
      label === "appended arguments"
        ? { ...original, data: Uint8Array.from([...original.data, 0xa1, 0x25]) }
        : original;
    for (const round of [0, 1]) {
      const feePayer = round === 0 ? payer : retry;
      const signed = await signCanonicalInstructions(
        {
          async getLatestBlockhash() {
            return {
              blockhash: svm.latestBlockhash(),
              lastValidBlockHeight: 999999n,
            };
          },
        },
        feePayer,
        [ix],
        {
          computeUnitLimit: 1400000,
          heapSize: 256 * 1024,
          loadedAccountsDataSizeLimit: 32 * 1024 * 1024,
        },
        [signer],
      );
      const wire = signed.transaction.serialize();
      const tx = getTransactionDecoder().decode(wire);
      const msg = getCompiledTransactionMessageDecoder().decode(
        tx.messageBytes,
      );
      assert(
        msg.version === 1 &&
          msg.numInstructions === 1 &&
          wire.length <= 4096 &&
          msg.numStaticAccounts <= 64,
      );
      const keys = msg.staticAccounts;
      const program = keys[msg.instructionHeaders[0].programAccountIndex];
      assert.equal(program, clearing);
      const { instructionData, instructionAccountIndices: indices } =
        msg.instructionPayloads[0];
      const {
        numSignerAccounts: sigs,
        numReadonlySignerAccounts: ro,
        numReadonlyNonSignerAccounts: rest,
      } = msg.header;
      function images(vm: LiteSVM) {
        return Array.from(indices, (i) => {
          const k = keys[i],
            q = vm.getAccount(k);
          return {
            key: encode(bytes(k)),
            owner: encode(bytes(q.exists ? q.programAddress : zero)),
            writable: i < sigs ? i < sigs - ro : i < keys.length - rest,
            signer: i < sigs,
            executable: q.exists && q.executable,
            lamports: q.exists ? q.lamports.toString() : "0",
            data: q.exists ? encode(q.data) : "",
          };
        });
      }
      const before = images(svm);
      const context = [profile, label, round].join(" ");
      if (lean) {
        assert.deepEqual(images(lean), before, context + " pre-state");
        assert.deepEqual(
          lean.getAccount(feePayer.address),
          svm.getAccount(feePayer.address),
          context + " payer",
        );
      }
      const res = svm.sendTransaction(tx);
      const failed = res instanceof FailedTransactionMetadata;
      const meta = failed ? res.meta() : res;
      const error = failed ? svmInstructionError(res) : null;
      const events = meta
        .logs()
        .filter((l) => l.startsWith("Program data: "))
        .map((l) => l.slice(14));
      const post = images(svm);
      function checkInvocation(outcome: typeof meta) {
        assert(
          outcome.logs().includes("Program " + clearing + " invoke [1]"),
          context,
        );
        const calls = outcome.innerInstructions().flat();
        assert.equal(calls.length, 0, context);
      }
      let leanCu: number | undefined;
      if (lean) {
        const observed = lean.sendTransaction(
          getTransactionDecoder().decode(wire),
        );
        const refused = observed instanceof FailedTransactionMetadata;
        const outcome = refused ? observed.meta() : observed;
        const reason = refused ? svmInstructionError(observed) : null;
        assert.deepEqual(
          reason,
          error,
          context + " result " + JSON.stringify({ reason, error }),
        );
        assert.equal(refused, failed, context + " status");
        assert.deepEqual(
          outcome
            .logs()
            .filter((l) => l.startsWith("Program data: "))
            .map((l) => l.slice(14)),
          events,
          context + " events",
        );
        checkInvocation(outcome);
        assert.equal(outcome.returnData().data().length, 0, context);
        assert.deepEqual(
          lean.getAccount(feePayer.address),
          svm.getAccount(feePayer.address),
          context + " payer",
        );
        const actual = images(lean);
        for (const [i, expected] of post.entries()) {
          assert.deepEqual(actual[i], expected, context + " account " + i);
        }
        leanCu = Number(outcome.computeUnitsConsumed());
        assert(leanCu > 0 && leanCu <= 1400000);
      }
      checkInvocation(meta);
      assert.equal(meta.returnData().data().length, 0);
      if (failed) assert.deepEqual(post, before, label);
      const cu = Number(meta.computeUnitsConsumed());
      assert(cu > 0 && cu <= 1400000);
      console.log(
        JSON.stringify({
          profile,
          label,
          round,
          slot: Number(now),
          time: Number(now),
          before,
          ix: encode(instructionData),
          post,
          events,
          error,
          messageHash: createHash("sha256").update(wire).digest("hex"),
          wire: wire.length,
          keys: keys.length,
          cu,
          leanCu,
        }),
      );
      if (round === 1) assert.deepEqual(error, { Custom: 6025 }, context);
      if (failed) break;
    }
  }
}
