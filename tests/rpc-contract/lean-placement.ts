/** Signed placement controls on the pinned local unified program.
 * These are inputs and Rust observations for a separate reference comparison.
 */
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
import { indexedCases, indexedPlacement } from "./lean-placement-ticks.js";
import {
  marketCases,
  marketFixture,
  targetMarket,
} from "./lean-placement-markets.js";

const clearing = c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;

const elf = readFileSync(process.argv[2] + "/rivalt_v03_clearing.so");
assert(
  readFileSync("onchain-lean/pilots/rust.sha256", "utf8")
    .split("\n")
    .includes(
      createHash("sha256").update(elf).digest("hex") +
        "  rivalt_v03_clearing.so",
    ),
);
const candidate = process.argv[3] ? readFileSync(process.argv[3]) : undefined;
const [payer, owner, delegate, third] = await Promise.all(
  [71, 72, 73, 74].map((n) => Keypair.fromSeed(new Uint8Array(32).fill(n))),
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
const portfolio = process.argv[4] === "portfolio";
const nested = process.argv[4] === "nested";
const access = nested || process.argv[4] === "access";
const relay = getAddressDecoder().decode(new Uint8Array(32).fill(211));
const caller = nested ? readFileSync(process.argv[5]) : undefined;
const accessCases = [
  "authorized",
  "other mode",
  "other mode session",
  "other mode revision",
  "other mode short row",
  "other mode extra",
];
const target = portfolio ? targetMarket : 3;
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

const [signing, signBump] = await pda("sign", bytes(domain));
const genesis = new Uint8Array(32).fill(7);
const now = 10000n,
  max = (1n << 64n) - 1n;
const encode = (data: ArrayLike<number>) =>
  Buffer.from(data).toString("base64");
// Only the risk image varies in these cases. The active market revision
// stays at five and the instruction uses its usual signed limits.
const scaledLimit = ((1n << 127n) - 1n) / 1000000n;
const snapshots = {
  "risk version": { version: 6 },
  "funded profile": { profile: 2 },
  "unknown profile": { profile: 3 },
  "zero sequence": { sequence: 0n },
  "wrong revision": { configRevision: 4n },
  "future slot": { publishSlot: now + 1n },
  "future time": { publishTime: now + 1n },
  "old time": { publishTime: now - 601n },
  "negative time": { publishTime: -1n },
  "negative due": { nextFundingTime: -1n },
  "unknown status": { settlementStatus: 3, defaultEpoch: 1n },
  "no policy": { riskPolicyVersion: 0n },
  "no epoch": { settlementStatus: 1, defaultEpoch: 0n },
  emergency: { settlementStatus: 2, defaultEpoch: 1n },
  "zero mark": { price: 0n },
  "negative mark": { price: -1n },
  "high mark": { price: 10n ** 15n + 1n },
  "last scalable": { price: scaledLimit },
  "scale overflow": { price: scaledLimit + 1n },
  "scale underflow": { price: -scaledLimit - 1n },
  "low index": { fundingIndex: -(10n ** 21n) - 1n },
  "high index": { fundingIndex: 10n ** 21n + 1n },
  "minimum index": { fundingIndex: -(10n ** 21n) },
  "maximum index": { fundingIndex: 10n ** 21n },
  "initial over": { initialBps: 10001 },
  "inverted margins": { maintenanceBps: 1001 },
  "maintenance over": { initialBps: 10000, maintenanceBps: 10000 },
  "age before funding": { publishSlot: now + 1n, nextFundingTime: now },
  "funding before status": { nextFundingTime: now, riskPolicyVersion: 0n },
  "status before scale": { riskPolicyVersion: 0n, price: scaledLimit + 1n },
  "scale before rates": { price: scaledLimit + 1n, initialBps: 10001 },
};
// Once a seed order has committed, install the same synthetic exposure
// on both banks. This tests placement on that state, not a fill history.
const unit = 10n ** 12n;
const tick = 10n ** 6n;
type Exposure = {
  q: bigint;
  quantity: bigint;
  basis: bigint;
  trading?: bigint;
  funding?: bigint;
  checkpoint?: bigint;
  index?: bigint;
  reduce?: boolean;
  restricted?: boolean;
  price?: bigint;
  fee?: bigint;
  cash?: bigint;
  sibling?: boolean;
};
const scenarios = new Map<string, Exposure>();
for (const side of [1n, -1n]) {
  const q = side * 3n;
  const base = { q, basis: q * 100n * unit + side * tick, quantity: -side };
  const add = (name: string, options: Partial<Exposure>) =>
    scenarios.set((side > 0n ? "long " : "short ") + name, {
      ...base,
      ...options,
    });
  add("partial", { reduce: true, price: 100n * tick - side });
  add("whole", { reduce: true, quantity: -q });
  add("reverse", { quantity: -4n * side, price: 100n * tick - side });
  add("extend", { quantity: side, sibling: true });
  add("reduce through zero", { reduce: true, quantity: -4n * side });
  add("reduce same side", { reduce: true, quantity: side });
  add("restricted close", { reduce: true, restricted: true, quantity: -q });
  add("restricted ordinary", { restricted: true });
  add("credit offset", {
    trading: 5n * unit + side * tick,
    price: 100n * tick - side * 5n * tick,
  });
  add("pending", {
    funding: -unit,
    checkpoint: -q * 123n,
    index: side * 3n * unit,
    sibling: true,
  });
  add("barely funded", { basis: q * 100n * unit, quantity: side, cash: 41n });
  add("tick short", {
    basis: q * 100n * unit,
    quantity: side,
    funding: -1n,
    cash: 41n,
  });
  add("debt", { trading: -100n * unit, sibling: true });
  add("reduce in debt", { reduce: true, trading: -100n * unit, sibling: true });
  add("funding limit", { funding: -(10n ** 32n), index: side, reduce: true });
  add("size limit", {
    q: side * 100000000n,
    basis: side * 10000000000n * unit,
    quantity: side,
    cash: 10n ** 15n,
  });
  add("fee only", { reduce: true, fee: 100n, basis: q * 100n * unit });
  add("fee over", { reduce: true, fee: 101n, basis: q * 100n * unit });
}
const active = process.argv[4] === "active";
const indexed = process.argv[4] === "indexed";
const cases = [
  ...Object.keys(snapshots),
  "replace",
  "siblings",
  "siblings short",
  "full pages",
  "reuse 2",
  "reuse 3",
  "reuse 4",
  "delegated",
  "no trade",
  "expired grant",
  "stale sequence",
  "zero generation",
  "wrong nonce",
  "wrong genesis",
  "wrong market",
  "wrong version",
  "wrong schema",
  "stale parent",
  "expired slot",
  "expired time",
  "due funding",
  "stale price",
  "limit trigger",
  "trigger bound",
  "buy below",
  "sell above",
  "unfunded",
  "exact cash",
  "cash minus one",
  "restricted",
  "no fee",
  "reduce flat",
  "bad epochs",
  "equal ids",
  "third leg",
  "split overflow",
  "three",
  "zero",
  "four",
  "counter end",
  "parent end",
  "nonce end",
  "stale revision",
  "session",
  "no position",
  "no witness",
  "extra",
  "old oracle boundary",
  "old time boundary",
  ...Array.from({ length: 32 }, (_, i) => `location ${i}`),
];
for (const packed of [false, true]) {
  const financial = packed ? position : margin;
  const [record, eb] = await pda("exec", bytes(financial));
  if (indexed && !packed) continue;
  if (portfolio && packed) continue;
  for (const label of access
    ? accessCases.filter((label) => !nested || label !== "other mode extra")
    : portfolio
      ? marketCases
      : indexed
        ? indexedCases
        : active
          ? scenarios.keys()
          : cases) {
    const scenario = scenarios.get(label);
    if (
      !packed &&
      (label.startsWith("location ") ||
        label.startsWith("reuse ") ||
        label === "full pages" ||
        label === "no witness" ||
        label === "no position")
    )
      continue;
    const reuse = label.startsWith("reuse ");
    const siblings = label.startsWith("siblings") || !!scenario?.sibling;
    const fillPages = label === "full pages";
    const delegated = ["delegated", "expired grant", "no trade"].includes(
      label,
    );
    const signer = delegated ? delegate : owner;
    const book = portfolio
      ? await marketFixture(label, domain, delegate.address, now)
      : undefined;
    const cash = book
      ? book.cash
      : scenario
        ? (scenario.cash ?? 100n)
        : fillPages
          ? 500n
          : label === "siblings short"
            ? 31n
            : label === "unfunded"
              ? 0n
              : label === "exact cash"
                ? 11n
                : label === "cash minus one"
                  ? 10n
                  : 100n;
    const departure = indexed ? await indexedPlacement(label, cash) : undefined;
    const sequence =
        label === "counter end" || departure?.kind === "sequence end"
          ? max
          : 4n,
      nonce =
        label === "nonce end" || departure?.kind === "nonce end" ? max : 0n;
    const parentSeq = label === "parent end" ? max : reuse ? 2n : 1n;
    function bank(binary: Buffer) {
      const vm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
      vm.addProgram(clearing, binary);
      if (caller) vm.addProgram(relay, caller);
      for (const actor of [payer, owner, delegate])
        fundLocalWallet(vm, actor.address, lamports(500000000n));
      const clock = vm.getClock();
      clock.slot = now;
      clock.unixTimestamp = now;
      vm.setClock(clock);
      return vm;
    }
    const svm = bank(elf);
    const lean = candidate && bank(candidate);
    if (lean) assert.equal(svm.latestBlockhash(), lean.latestBlockhash());
    function put(address: Address, contents: ArrayLike<number>) {
      const data = Uint8Array.from(contents),
        space = BigInt(data.length);
      for (const vm of lean ? [svm, lean] : [svm])
        vm.setAccount({
          address,
          programAddress: clearing,
          data,
          space,
          executable: false,
          lamports: lamports(svm.minimumBalanceForRentExemption(space)),
        });
    }
    const rates = { initialBps: 1000, maintenanceBps: 500 };
    put(
      signing,
      c.getOrderSigningDomainEncoder().encode({
        version: 7,
        bump: signBump,
        domain,
        genesis,
        signatureVersion: 7,
      }),
    );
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
        nextMarket: portfolio ? 64 : 4,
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
        publishSlot:
          now -
          (label === "stale price"
            ? 4001n
            : label === "old oracle boundary"
              ? 4000n
              : 0n),
        publishTime: now - (label === "old time boundary" ? 600n : 0n),
        price: 100000000n,
        confidence: 0n,
        confidenceBps: 1,
        configRevision: 5n,
        ...rates,
        fundingIndex: 0n,
        fundingEpoch: 1n,
        nextFundingTime: label === "due funding" ? now : now + 3600n,
        settlementStatus: label === "restricted" ? 1 : 0,
        riskPolicyVersion: 1n,
        defaultEpoch: label === "restricted" ? 1n : 0n,
        sequence: 4n,
        crossHolds: 0,
        isolatedDefault: false,
        ...(Object.hasOwn(snapshots, label)
          ? snapshots[label as keyof typeof snapshots]
          : {}),
      }),
    );

    const slot = {
      market: target,
      q: 0n,
      basis: 0n,
      checkpoint: 0n,
      trading: 0n,
      funding: 0n,
      generation: 1n,
      reservations: 0n,
      openOrders: 0,
      ...departure?.fields,
    };
    const mode = label.startsWith("other mode")
      ? Number(packed)
      : Number(!packed);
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
      cash: packed ? 0n : cash,
      reserved: book?.held ?? 0n,
      children: packed ? 1 : 0,
      sequence: parentSeq,
      delegate: delegated ? delegate.address : zero,
      delegateExpiry: delegated
        ? now + (label === "expired grant" ? 0n : 10n)
        : 0n,
      delegateFlags: delegated ? (label === "no trade" ? 2 : 1) : 0,
      slots: book?.slots ?? [],
      liquidationSession:
        label === "session" || label === "other mode session" ? 1n : 0n,
    };
    if (book) for (const [key, image] of book.inputs) put(key, image);
    put(margin, pad(c.getMarginEncoder().encode(parent), 1698));
    const rec = {
      version: 7,
      bump: eb,
      financial,
      domain,
      cross: mode,
      market: packed ? target : 0,
      shard: 0,
      indexed: 0,
      side: 0,
      pageId: 0n,
      offset: 0,
      incarnation: 0n,
      cohortGeneration: 0n,
      sequence,
      orderNonce: nonce,
      ...departure?.record,
    };
    put(record, c.getExecutionRecordEncoder().encode(rec));
    if (departure) put(departure.address, departure.data);

    if (packed) {
      put(
        position,
        c.getIsolatedEncoder().encode({
          version: 7,
          bump: pb,
          margin,
          subId: 0,
          closed: 0,
          cash,
          core: slot,
          fundedRemainder: 0n,
        }),
      );
    }
    // Keep the same bank across the whole history. Prepare each address
    // once and retain both the prior reservation and any neighboring rows.
    const rounds = scenario
      ? 2
      : fillPages
        ? 33
        : label === "siblings short"
          ? 2
          : label === "replace" || siblings
            ? 3
            : 1;
    for (let round = 0; round < rounds; round++) {
      const offset = label.startsWith("location ")
        ? Number(label.slice(9))
        : fillPages
          ? Math.min(31, round)
          : siblings
            ? Math.min(round, 1)
            : 0;
      const number = Math.floor(offset / 16);
      const id = BigInt(
        (Number(reuse) + 1 + (siblings || fillPages ? offset : 0)) * 64 +
          offset,
      );
      const encodedId = Buffer.alloc(8);
      encodedId.writeBigUInt64LE(id);
      const [legacy, legacyBump] = await pda(
        "resting",
        bytes(margin),
        encodedId,
      );
      const [order, ob] = packed
        ? await pda(
            "orders_v1",
            bytes(margin),
            bytes(position),
            Uint8Array.of(number),
          )
        : [legacy, legacyBump];
      if (!svm.getAccount(order).exists) {
        if (packed) {
          const page = pad(
            c.getOrderPageEncoder().encode({
              format: 1,
              bump: ob,
              margin,
              financial,
              payer: owner.address,
              number,
              active: 0,
            }),
            6349,
          );
          if (reuse) {
            // Synthetic terminal predecessor at the same page and row.
            page.set(
              c.getRestingOrderEncoder().encode({
                version: 7,
                bump: ob,
                margin,
                financial,
                signer: owner.address,
                id: 64n,
                revision: 2n,
                generation: 1n,
                status: Number(label.slice(6)),
                remaining: 0n,
                placedLots: 1n,
                placedRisk: 10n,
                feeLeft: 0n,
                risk: 0n,
                genesis,
                signatureVersion: 7,
                market: 3,
                buy: true,
                terms: {
                  partial: false,
                  explicit: false,
                  reduceOnly: false,
                  trigger: 0,
                  triggerPrice: 0n,
                  limitPrice: 100000000n,
                },
                allIn: 101n,
                expirySlot: now,
                expiryTime: now,
                candidates: [1, 2, 3].map((id) => ({
                  id,
                  authorityEpoch: 1n,
                  controlEpoch: 1n,
                  shapeEpoch: 1n,
                  depthEpoch: 1n,
                  exactLots: 0n,
                })),
              }),
              109,
            );
          }
          put(order, page);
        } else {
          const initial = Buffer.alloc(390);
          initial.set(c.RESTING_ORDER_DISCRIMINATOR);
          initial[8] = 7;
          initial[9] = ob;
          initial.set(bytes(margin), 10);
          initial.writeBigUInt64LE(id, 42);
          put(order, initial);
        }
      }
      if (label === "other mode short row") {
        const row = svm.getAccount(order);
        assert(row.exists);
        put(order, row.data.slice(0, 96));
      }
      const creating = fillPages
        ? round < 32
        : siblings
          ? round < 2
          : round === 0;
      const n =
        round === 1
          ? 1
          : label === "zero"
            ? 0
            : label === "four"
              ? 4
              : ["three", "third leg", "replace"].includes(label)
                ? 3
                : 2;
      const exact =
        label === "third leg" ||
        label === "split overflow" ||
        label === "three";
      const terms = {
        explicit: exact,
        partial: true,
        reduceOnly: label === "reduce flat",
        limitPrice:
          round === 1
            ? 90000000n
            : label === "buy below"
              ? 95000000n
              : label === "sell above"
                ? 102000000n
                : 100000000n,
        trigger: label === "trigger bound" ? 2 : 0,
        triggerPrice:
          label === "limit trigger"
            ? 1n
            : label === "trigger bound"
              ? 10n ** 15n
              : 0n,
      };
      const route = {
        genesis: label === "wrong genesis" ? new Uint8Array(32) : genesis,
        schema: label === "wrong schema" ? 6 : 7,
        signatureVersion: label === "wrong version" ? 6 : 7,
        market: label === "wrong market" ? 4 : target,
        buy: label !== "sell above",
        quantity:
          round === 1
            ? 2n
            : label === "third leg"
              ? 3n
              : label === "three"
                ? 2n
                : 1n,
        allIn: 301000000n,
        maxFee: label === "no fee" ? 0n : 1n,
        expectedMarginSequence:
          label === "stale parent" ? 0n : parentSeq + BigInt(round),
        expectedSequence:
          label === "stale sequence" ? 5n : sequence + BigInt(round),
        expectedGeneration: label === "zero generation" ? 0n : 1n,
        nonce:
          label === "wrong nonce" || departure?.kind.endsWith("before nonce")
            ? 5n
            : nonce + BigInt(round),
        expirySlot: label === "expired slot" ? now : now + 1n,
        expiryTime: label === "expired time" ? now : now + 1n,
        candidates: Array.from({ length: n }, (_, i) => ({
          id: label === "equal ids" ? 1 : i + 1,
          authorityEpoch: 1n,
          controlEpoch: 1n,
          shapeEpoch: 1n,
          depthEpoch: label === "bad epochs" ? 0n : 1n,
          exactLots:
            label === "split overflow" && i === 0
              ? max
              : exact && (i < 2 || label === "third leg")
                ? 1n
                : 0n,
        })),
      };
      if (scenario && round === 1) {
        const account = svm.getAccount(financial);
        assert(account.exists);
        const image = Buffer.from(account.data);
        const start = packed ? 53 : 154;
        const i128 = (buffer: Buffer, offset: number, value: bigint) => {
          buffer.writeBigUInt64LE(BigInt.asUintN(64, value), offset);
          buffer.writeBigInt64LE(value >> 64n, offset + 8);
        };
        image.writeBigInt64LE(scenario.q, start + 4);
        i128(image, start + 12, scenario.basis);
        i128(image, start + 28, scenario.checkpoint ?? 0n);
        i128(image, start + 44, scenario.trading ?? 0n);
        i128(image, start + 60, scenario.funding ?? 0n);
        put(financial, image);
        const entry = svm.getAccount(risk);
        assert(entry.exists);
        const snapshot = Buffer.from(entry.data);
        i128(snapshot, 181, scenario.index ?? 0n);
        if (scenario.restricted) {
          snapshot[213] = 1;
          snapshot.writeBigUInt64LE(1n, 222);
        }
        put(risk, snapshot);
        terms.reduceOnly = !!scenario.reduce;
        terms.limitPrice = scenario.price ?? 100n * tick;
        route.buy = scenario.quantity > 0n;
        route.quantity = route.buy ? scenario.quantity : -scenario.quantity;
        route.maxFee = scenario.fee ?? 1n;
      }
      if (departure) {
        route.buy = departure.fields.q > 0n;
        if (departure.kind === "short cash") route.maxFee = 101n;
      }
      if (book) {
        terms.reduceOnly = label === "restricted reduction";
        route.buy =
          terms.reduceOnly ||
          (book.slots.find((x) => x.market === target)?.q ?? 0n) >= 0n;
      }
      const args = {
        signer,
        domain,
        signing,
        market,
        marketState: state,
        risk,
        layout,
        margin,
        record,
        order,
        terms,
        route,
        revision:
          label === "stale revision" || label === "other mode revision"
            ? 2n
            : creating
              ? 0n
              : 1n,
        readonlyWitnesses: book
          ? [
              ...book.witnesses,
              ...(label === "extra witness" ? [third.address] : []),
            ]
          : label === "extra" ||
              label === "other mode extra" ||
              departure?.kind === "extra witness"
            ? packed
              ? [legacy, third.address]
              : [third.address]
            : packed && creating && label !== "no witness"
              ? [legacy]
              : [],
        writableWitnesses:
          departure && !departure.kind.startsWith("missing page")
            ? departure.kind === "reorder"
              ? [departure.address, position]
              : [position, departure.address]
            : packed && label !== "no position"
              ? [position]
              : [],
      };
      const ix: Instruction = packed
        ? c.getPlacePackedOrderInstruction({ ...args, id })
        : c.getPlaceRestingOrderInstruction(args);
      const outer: Instruction = nested
        ? {
            programAddress: relay,
            accounts: [...(ix.accounts ?? []), { address: clearing, role: 0 }],
            data: ix.data,
          }
        : ix;
      const signed = await signCanonicalInstructions(
        {
          async getLatestBlockhash() {
            return {
              blockhash: svm.latestBlockhash(),
              lastValidBlockHeight: 999999n,
            };
          },
        },
        payer,
        [outer],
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
      assert.equal(program, nested ? relay : clearing);
      const height = program === clearing ? 1 : 2;
      const { instructionData, instructionAccountIndices: all } =
        msg.instructionPayloads[0];
      if (height === 2) {
        assert.equal(keys[all[all.length - 1]], clearing);
        assert.equal(all.length, packed ? 13 : 11);
      }
      const indices = height === 2 ? all.slice(0, -1) : all;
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
      const context = [packed ? "packed" : "individual", label, round].join(
        " ",
      );
      if (lean) {
        assert.deepEqual(images(lean), before, context + " pre-state");
        assert.deepEqual(
          lean.getAccount(payer.address),
          svm.getAccount(payer.address),
          context + " payer",
        );
      }
      // Supply the address service from the actual stored ID for an individual
      // order. A packed creation uses the ID in the instruction instead.
      const [address, addressBump] = await pda(
        "resting",
        bytes(margin),
        packed
          ? Buffer.from(instructionData).subarray(-8)
          : Buffer.from(before[9].data, "base64").subarray(42, 50),
      );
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
          outcome
            .logs()
            .includes("Program " + clearing + " invoke [" + height + "]"),
          context,
        );
        const calls = outcome.innerInstructions().flat();
        assert.equal(calls.length, height - 1, context);
        if (height === 2) {
          const call = calls[0].instruction();
          assert.equal(keys[call.programIdIndex()], clearing);
          assert.deepEqual(Array.from(call.accounts()), Array.from(indices));
          assert.deepEqual(
            Array.from(call.data()),
            Array.from(instructionData),
          );
        }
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
          lean.getAccount(payer.address),
          svm.getAccount(payer.address),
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
      if (scenario) {
        if (round === 0) assert.equal(failed, false, context);
      } else if (reuse || siblings || fillPages) {
        assert.equal(
          failed,
          label === "siblings short" && round === 1,
          label + " " + round,
        );
      }
      const cu = Number(meta.computeUnitsConsumed());
      assert(cu > 0 && cu <= 1400000);
      console.log(
        JSON.stringify({
          label,
          round,
          packed,
          height,
          legacy: encode(bytes(address)),
          legacyBump: addressBump,
          program: encode(bytes(clearing)),
          pageAddress: encode(bytes(order)),
          pageBump: ob,
          slot: Number(now),
          time: Number(now),
          before,
          ix: encode(instructionData),
          post,
          events,
          error,
          wire: wire.length,
          keys: keys.length,
          cu,
          leanCu,
        }),
      );
    }
  }
}
