/** Exercise direct cancellation and the independent keeper paths against schema 7. */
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
const elf = readFileSync(
  process.argv[2] ?? "target/unified-deploy/rivalt_v03_clearing.so",
);
// Supply the prior schema-7 ELF only when reproducing the original mask difference.
const control = process.argv[3] ? readFileSync(process.argv[3]) : undefined;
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
const marketId = Uint8Array.of(3, 0, 0, 0);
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
type Case = {
  name: string;
  flags: number;
  signer?: typeof owner;
  replace?: boolean;
  revoke?: boolean;
  grantExpired?: boolean;
  expired?: "slot" | "time";
  maintenance?: "healthy" | "breach";
  stale?: boolean;
  expected: "cancel" | "expire" | number;
};
const cases: Case[] = Array.from({ length: 8 }, (_, flags) => ({
  name: "mask " + flags,
  flags,
  expected: flags & 2 ? "cancel" : 6001,
}));
cases.push(
  { name: "owner", flags: 0, signer: owner, expected: "cancel" },
  { name: "exact grant expiry", flags: 2, grantExpired: true, expected: 6001 },
  { name: "replaced delegate", flags: 2, replace: true, expected: 6001 },
  {
    name: "replacement",
    flags: 2,
    replace: true,
    signer: third,
    expected: "cancel",
  },
  { name: "revoked", flags: 2, revoke: true, expected: 6001 },
  {
    name: "expired by time",
    flags: 1,
    signer: third,
    expired: "time",
    expected: "expire",
  },
  {
    name: "expired by slot",
    flags: 0,
    signer: third,
    expired: "slot",
    expected: "expire",
  },
  {
    name: "healthy keeper",
    flags: 0,
    signer: third,
    maintenance: "healthy",
    expected: 6001,
  },
  {
    name: "maintenance breach",
    flags: 0,
    signer: third,
    maintenance: "breach",
    expected: "cancel",
  },
  { name: "stale revision", flags: 2, stale: true, expected: 6025 },
);
let commits = 0,
  refusals = 0,
  releases = 0,
  grants = 0,
  comparisons = 0;
for (const packed of [false, true]) {
  const financial = packed ? position : margin;
  const [record, eb] = await pda("exec", bytes(financial));
  const [order, ob] = packed
    ? await pda("orders_v1", bytes(margin), bytes(position), Uint8Array.of(0))
    : await pda(
        "resting",
        bytes(margin),
        Uint8Array.of(64, 0, 0, 0, 0, 0, 0, 0),
      );
  for (const t of cases) {
    const label = (packed ? "packed " : "individual ") + t.name;
    const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
    svm.addProgram(clearing, elf);
    for (const actor of [payer, owner, delegate, third, retry])
      fundLocalWallet(svm, actor.address, lamports(500000000n));
    function advance(clockTime: bigint) {
      const clock = svm.getClock();
      clock.slot = now;
      clock.unixTimestamp = clockTime;
      svm.setClock(clock);
    }
    advance(now - 1n);
    const tracked: Address[] = [];
    function put(address: Address, contents: ArrayLike<number>) {
      const data = Uint8Array.from(contents),
        space = BigInt(data.length);
      svm.setAccount({
        address,
        programAddress: clearing,
        data,
        space,
        executable: false,
        lamports: lamports(svm.minimumBalanceForRentExemption(space)),
      });
      tracked.push(address);
    }
    function read(address: Address) {
      const row = svm.getAccount(address);
      assert(row.exists, label);
      return Buffer.from(row.data);
    }
    const snapshot = () => tracked.map((k) => svm.getAccount(k));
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
        nextMarket: 4,
      }),
    );
    put(
      market,
      c.getMarketEncoder().encode({
        version: 7,
        bump: mb,
        domain,
        id: 3,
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
        market: 3,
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
        marketId: 3,
        source: delegate.address,
        sourceSequence: 3n,
        publishSlot: now,
        publishTime: now,
        price: t.maintenance === "breach" ? 50000000n : 100000000n,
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
    // A one-lot long at 100 has 39 cash. Its only order holds one atom of fee reserve.
    const slot = {
      market: 3,
      q: 1n,
      basis: 100n * 10n ** 12n,
      checkpoint: 0n,
      trading: 0n,
      funding: 0n,
      generation: 1n,
      reservations: 1n,
      openOrders: 1,
    };
    const mode = packed ? 0 : 1;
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
      cash: packed ? 0n : 39n,
      reserved: packed ? 0n : 1n,
      children: packed ? 1 : 0,
      sequence: 3n,
      delegate: zero,
      delegateExpiry: 0n,
      delegateFlags: 0,
      slots: packed ? [] : [slot],
      liquidationSession: !packed && t.maintenance ? 1n : 0n,
    };
    put(margin, pad(c.getMarginEncoder().encode(parent), 1698));
    const rec = {
      version: 7,
      bump: eb,
      financial,
      domain,
      cross: mode,
      market: packed ? 3 : 0,
      shard: 0,
      indexed: packed ? 2 : 0,
      side: 0,
      pageId: 0n,
      offset: 0,
      incarnation: 0n,
      cohortGeneration: 0n,
      sequence: 4n,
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
      market: 3,
      buy: false,
      terms,
      allIn: 99000000n,
      expirySlot: now + (t.expired === "slot" ? 0n : 10n),
      expiryTime: now + (t.expired === "time" ? 0n : 10n),
      candidates: [
        {
          id: 1,
          authorityEpoch: 1n,
          controlEpoch: 1n,
          shapeEpoch: 1n,
          depthEpoch: 1n,
          exactLots: 0n,
        },
      ],
      generation: 1n,
      revision,
      placedLots: 1n,
      placedRisk: 0n,
      remaining: 1n,
      risk: 0n,
      feeLeft: 1n,
      status: 1,
    };
    const row = pad(c.getRestingOrderEncoder().encode(live), 390);
    const ip = {
      version: 7,
      bump: pb,
      margin,
      subId: 0,
      closed: 0,
      cash: 39n,
      core: slot,
      fundedRemainder: 0n,
    };
    if (packed) {
      put(position, c.getIsolatedEncoder().encode(ip));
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
      put(
        tick,
        pad(
          c.getRiskTickPageEncoder().encode({
            version: 7,
            bump: tb,
            market: 3,
            side: 0,
            shard: 0,
            pageId: 0n,
            incarnation: 1n,
            occupied: 0n,
          }),
          4393,
        ),
      );
    } else put(order, row);

    async function send(
      ix: Instruction,
      actor: typeof owner,
      feePayer = payer,
    ) {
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
          computeUnitLimit: 400000,
          heapSize: 256 * 1024,
          loadedAccountsDataSizeLimit: 32 * 1024 * 1024,
        },
        [actor],
      );
      const wire = getTransactionDecoder().decode(
        signed.transaction.serialize(),
      );
      const message = getCompiledTransactionMessageDecoder().decode(
        wire.messageBytes,
      );
      assert.equal(message.version, 1);
      if (
        control &&
        ix.programAddress === clearing &&
        actor === delegate &&
        feePayer === payer &&
        (t.name === "mask 1" || t.name === "mask 2")
      ) {
        // Same signed cancellation and post-grant state. Only the clearing ELF differs.
        const old = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
        old.addProgram(clearing, control);
        old.setClock(svm.getClock());
        for (const address of [...tracked, payer.address, actor.address]) {
          const data = svm.getAccount(address);
          assert(data.exists);
          old.setAccount({
            address,
            programAddress: data.programAddress,
            executable: data.executable,
            lamports: data.lamports,
            space: data.space,
            data: data.data,
          });
        }
        assert.equal(old.latestBlockhash(), svm.latestBlockhash());
        const priorTx = old.sendTransaction(wire);
        const error =
          priorTx instanceof FailedTransactionMetadata
            ? svmInstructionError(priorTx)
            : null;
        assert.deepEqual(
          error,
          t.flags === 1 ? null : { Custom: packed ? 6027 : 6001 },
          label + " prior",
        );
        comparisons++;
      }
      const tx = svm.sendTransaction(wire);
      const failed = tx instanceof FailedTransactionMetadata;
      const meta = failed ? tx.meta() : tx;
      const events = meta
        .logs()
        .filter((l) => l.startsWith("Program data: "))
        .map((l) => Buffer.from(l.slice(14), "base64"));
      return { error: failed ? svmInstructionError(tx) : null, events };
    }
    async function grant(flags: number, recipient: Address, expiry: bigint) {
      const ix = c.getSetDelegateInstruction({
        owner,
        margin,
        key: recipient,
        flags,
        expiry,
      });
      assert.equal((await send(ix, owner)).error, null, label);
      const stored = c.getMarginDecoder().decode(read(margin));
      assert.deepEqual(
        [stored.delegate, stored.delegateExpiry, stored.delegateFlags],
        [recipient, expiry, flags],
        label,
      );
      grants++;
    }
    if (t.flags)
      await grant(t.flags, delegate.address, now + (t.grantExpired ? 0n : 1n));
    if (t.revoke || !t.flags) await grant(0, zero, 0n);
    if (t.replace) await grant(2, third.address, now + 1n);
    advance(now);
    const before = snapshot();
    const prior = c.getMarginDecoder().decode(read(margin));
    const signer = t.signer ?? delegate;
    // Direct cancellation supplies no risk witnesses. The independent keeper cases
    // supply both inputs for a fresh health calculation.
    const readonlyWitnesses = t.maintenance ? [state, risk] : [];
    const args = {
      signer,
      domain,
      market,
      layout,
      margin,
      record,
      order,
      revision: t.stale ? revision - 1n : revision,
      readonlyWitnesses,
      writableWitnesses: packed ? [position, tick] : [],
    };
    const ix = packed
      ? c.getCancelPackedOrderInstruction({ ...args, id })
      : c.getCancelRestingOrderInstruction(args);
    const result = await send(ix, signer);
    if (typeof t.expected === "number") {
      // A packed order lacking direct authority enters the keeper branch, which
      // requires portfolio witnesses. An individual cross order also requires a session.
      const missing = packed && !t.maintenance && t.expected === 6001;
      assert.deepEqual(
        result.error,
        { Custom: missing ? 6027 : t.expected },
        label,
      );
      assert.deepEqual(result.events, [], label);
      assert.deepEqual(snapshot(), before, label);
      refusals++;
      continue;
    }
    assert.equal(result.error, null, label);
    const closed = {
      ...live,
      revision: revision + 1n,
      status: t.expected === "expire" ? 4 : 3,
      feeLeft: 0n,
      remaining: 0n,
    };
    const updated = pad(c.getRestingOrderEncoder().encode(closed), 390);
    assert.deepEqual(
      read(order).subarray(packed ? 109 : 0, packed ? 499 : 390),
      updated,
      label,
    );
    const cleared = { ...slot, reservations: 0n, openOrders: 0 };
    const expectedParent = {
      ...prior,
      sequence: prior.sequence + 1n,
      reserved: 0n,
      slots: packed ? [] : [cleared],
    };
    assert.deepEqual(
      read(margin),
      pad(c.getMarginEncoder().encode(expectedParent), 1698),
      label,
    );
    const receipt = c.getExecutionRecordDecoder().decode(read(record));
    const finalRec = {
      ...rec,
      sequence: rec.sequence + 1n,
      ...(packed
        ? { indexed: 1, offset: 61, incarnation: 1n, cohortGeneration: 1n }
        : {}),
    };
    assert.deepEqual(
      read(record),
      Buffer.from(c.getExecutionRecordEncoder().encode(finalRec)),
      label,
    );
    if (packed) {
      const terminal = c.getOrderPageEncoder().encode({
        format: 1,
        bump: ob,
        margin,
        financial,
        payer: owner.address,
        number: 0,
        active: 0,
      });
      assert.deepEqual(
        read(order),
        Buffer.concat([Buffer.from(terminal), updated, Buffer.alloc(15 * 390)]),
        label,
      );
      assert.deepEqual(
        read(position),
        Buffer.from(c.getIsolatedEncoder().encode({ ...ip, core: cleared })),
        label,
      );
      assert.deepEqual(
        [receipt.indexed, receipt.pageId, receipt.offset],
        [1, 0n, 61],
        label,
      );
      assert.equal(
        c.getRiskTickPageDecoder().decode(read(tick)).occupied,
        1n << 61n,
        label,
      );
    }
    const event = c
      .getRestingOrderChangedEventEncoder()
      .encode({ ...closed, schema: 7, reserved: 0n });
    const events = [Buffer.from(event)];
    if (packed) {
      const membership = c.getTickMembershipChangedEventEncoder().encode({
        schema: 7,
        domain,
        market: 3,
        shard: 0,
        position,
        sequence: 5n,
        before: null,
        after: {
          side: 0,
          pageId: 0n,
          offset: 61,
          incarnation: 1n,
          generation: 1n,
          q: 1n,
          w: 61n * 10n ** 12n,
          cash: 39n * 10n ** 12n,
        },
      });
      events.unshift(Buffer.from(membership));
    }
    assert.deepEqual(result.events, events, label);
    commits++;
    // A different fee payer produces a fresh signature for the old revision.
    const committed = snapshot();
    const again = await send(ix, signer, retry);
    assert.deepEqual(again.error, { Custom: 6025 }, label);
    assert.deepEqual(again.events, [], label);
    assert.deepEqual(snapshot(), committed, label);
    releases++;
  }
}
if (control) assert.equal(comparisons, 4);
console.log({
  grants,
  commits,
  refusals,
  repeatedRevisionRefusals: releases,
  comparisons,
});
