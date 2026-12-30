/** Identical signed v1 creation, publication, configuration and read-only quote calls on two fresh local pricing banks. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import {
  address,
  getAddressDecoder,
  getAddressEncoder,
  getCompiledTransactionMessageDecoder,
  getProgramDerivedAddress,
  getTransactionDecoder,
  lamports,
  type Address,
  type Instruction,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { FailedTransactionMetadata, LiteSVM } from "litesvm";
import * as maker from "@rivalt/sdk/v03-maker";
import { signCanonicalInstructions } from "@rivalt/sdk";
import { fundLocalWallet } from "./local-sol.js";
import { svmInstructionError } from "./instruction-errors.js";

const programs = [
  maker.RIVALT_V03_MAKER_PROGRAM_ADDRESS,
  address("HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe"),
];
function artifact(path: string, table: string, name: string) {
  const code = readFileSync(path);
  const hash = createHash("sha256").update(code).digest("hex");
  assert(
    readFileSync(table, "utf8")
      .split("\n")
      .includes(hash + "  " + name + ".so"),
    name,
  );
  return code;
}
const create = process.argv[4] === "--book";
const quote = process.argv[4] === "--quote";
const manage = process.argv[4] === "--manage";
const moduleName = manage
  ? "manage"
  : create
    ? "book"
    : quote
      ? "quote"
      : "publish";
const lean = artifact(
  process.argv[3],
  "onchain-lean/program/" + moduleName + ".sha256",
  moduleName,
);
const key = (n: number) =>
  getAddressDecoder().decode(new Uint8Array(32).fill(n));
const bytes = (a: Address) => Array.from(getAddressEncoder().encode(a));
const [payer, owner, updater, stranger] = await Promise.all(
  [121, 122, 123, 124].map((n) => Keypair.fromSeed(new Uint8Array(32).fill(n))),
);
const domain = key(5),
  market = key(6),
  capital = key(7);
const zero = key(0),
  now = 300n,
  max = (1n << 64n) - 1n;
const budget = {
  computeUnitLimit: 1_400_000,
  heapSize: 256 * 1024,
  loadedAccountsDataSizeLimit: 32 * 1024 * 1024,
};
const ladder = Array.from({ length: 8 }, (_, i) => ({
  endLots: i === 0 ? 10n : 0n,
  offset: 0n,
  slope: 0n,
}));
const shape = {
  mode: 1,
  ttlSlots: 100,
  target: 0n,
  skewStep: 1n,
  skewTick: 0n,
  longCap: 10n,
  shortCap: 10n,
  bidCount: 1,
  askCount: 1,
  bids: ladder,
  asks: ladder,
};
type Case = {
  direct?: boolean;
  otherController?: boolean;
  actor?: typeof owner;
  expiry?: bigint;
  noUpdater?: boolean;
  time?: bigint;
  slot?: bigint;
  expectedEpoch?: bigint;
  expectedSequence?: bigint;
  epoch?: bigint;
  sequence?: bigint;
  anchor?: bigint;
  priceEpoch?: bigint;
  priceTime?: bigint;
  version?: number;
  id?: number;
  side?: number;
  inventory?: bigint;
  lots?: bigint;
  consumed?: bigint;
  len?: number;
  count?: number;
  signer?: boolean;
  writable?: boolean;
  staleBook?: boolean;
  stalePrice?: boolean;
  wrongBook?: boolean;
  wrongPrice?: boolean;
  link?: boolean;
  bookSize?: number;
  priceSize?: number;
  ttlSlots?: number;
  bidEnd?: bigint;
  mode?: number;
  fields?: Partial<typeof shape>;
  noDomain?: boolean;
  noMarket?: boolean;
  noCapital?: boolean;
  otherBookSeed?: boolean;
  rent?:
    | "short book"
    | "short price"
    | "exact"
    | "one left"
    | "below base"
    | "at base";
};

const cases: [string, Case][] = [
  ["owner", {}],
  ["different book capital seed", { otherBookSeed: true }],
  // Publication inherits the stored shape. Shape validation belongs to the book writers.
  ["disabled book", { mode: 0 }],
  ["ttl limit", { ttlSlots: 800 }],
  ["zero ttl", { ttlSlots: 0 }],
  ["past ttl limit", { ttlSlots: 801 }],
  ["depth limit", { bidEnd: 100000000n }],
  ["past depth limit", { bidEnd: 100000001n }],
  ["owner after expiry", { expiry: 0n }],
  ["owner without updater", { noUpdater: true }],
  ["delegated", { actor: updater }],
  ["last delegated slot", { actor: updater, expiry: now + 1n }],
  ["at expiry", { actor: updater, expiry: now }],
  ["expired", { actor: updater, expiry: now - 1n }],
  ["no mandate", { actor: updater, noUpdater: true }],
  ["unrelated", { actor: stranger }],
  ["wrong epoch", { expectedEpoch: 1n }],
  ["wrong sequence", { expectedSequence: 3n }],
  ["new price", { sequence: 0n }],
  ["last increment", { sequence: max - 1n }],
  ["overflow", { sequence: max }],
  ["epoch limit", { epoch: max }],
  ["last slot", { slot: max }],
  ["expired at limit", { slot: max, expiry: max, actor: updater }],
  ["negative time", { time: -1n }],
  ["zero time", { time: 0n }],
  ["last time", { time: (1n << 63n) - 1n }],
  ["authority before epoch", { actor: stranger, expectedEpoch: 1n }],
  ["epoch before price", { expectedEpoch: 1n, anchor: 0n }],
  ["price before overflow", { sequence: max, anchor: 0n }],
  ["unsigned", { signer: false }],
  ["read only", { writable: false }],
  ["book version", { staleBook: true }],
  ["price version", { stalePrice: true }],
  ["different book", { wrongBook: true }],
  ["different price", { wrongPrice: true }],
  ["link", { link: false }],
];
for (const anchor of [0n, 1n, 999999n, 1000000n, 1000001n, max])
  cases.push(["anchor " + anchor, { anchor }]);
for (const len of [8, 9, 15, 16, 23, 24, 31, 32, 33, 64, 1040])
  cases.push(["length " + len, { len }]);
for (const count of [0, 1, 2, 4]) cases.push(["count " + count, { count }]);
for (const bookSize of [618, 620, 627])
  cases.push(["book width " + bookSize, { bookSize }]);
for (const priceSize of [81, 83, 90])
  cases.push(["price width " + priceSize, { priceSize }]);

const empty = ladder.map(() => ({ endLots: 0n, offset: 0n, slope: 0n }));
const full = ladder.map((_, i) => ({
  endLots: BigInt(i + 1),
  offset: BigInt(i),
  slope: 1n,
}));
function regions(endLots: bigint, offset: bigint, slope: bigint) {
  return [
    { ...ladder[0], slope: 1n },
    { endLots, offset, slope },
    ...empty.slice(2),
  ];
}
const createCases: [string, Case][] = [
  ["create", {}],
  ["one short of book", { rent: "short book" }],
  ["one short of price", { rent: "short price" }],
  ["exact creation rent", { rent: "exact" }],
  ["one lamport remaining", { rent: "one left" }],
  ["one short of exempt remainder", { rent: "below base" }],
  ["exact exempt remainder", { rent: "at base" }],
  ["no updater", { noUpdater: true }],
  ["first valid expiry", { expiry: now + 1n }],
  ["expiry now", { expiry: now }],
  ["expiry past", { expiry: now - 1n }],
  ["zero updater live expiry", { noUpdater: true, expiry: 1n }],
  ["zero domain", { noDomain: true }],
  ["zero market", { noMarket: true }],
  ["zero capital", { noCapital: true }],
  ["disabled", { mode: 0 }],
  ["reduce only", { mode: 3 }],
  ["unsupported mode", { mode: 2 }],
  ["minimum ttl", { ttlSlots: 1 }],
  ["maximum ttl", { ttlSlots: 800 }],
  ["zero ttl", { ttlSlots: 0 }],
  ["long ttl", { ttlSlots: 801 }],
  ["maximum depth", { bidEnd: 100000000n }],
  ["too deep", { bidEnd: 100000001n }],
  ["negative target", { fields: { target: -100000000n } }],
  ["positive target", { fields: { target: 100000000n } }],
  ["target below", { fields: { target: -100000001n } }],
  ["target above", { fields: { target: 100000001n } }],
  ["minimum int", { fields: { target: -(1n << 63n) } }],
  ["zero step", { fields: { skewStep: 0n } }],
  ["large step", { fields: { skewStep: max } }],
  ["tick limit", { fields: { skewTick: 1000n } }],
  ["tick above", { fields: { skewTick: 1001n } }],
  ["long cap", { fields: { longCap: 100000001n } }],
  ["short cap", { fields: { shortCap: 100000001n } }],
  ["empty", { fields: { bidCount: 0, askCount: 0, bids: empty, asks: empty } }],
  ["one side", { fields: { bidCount: 0, bids: empty } }],
  ["unused region", { fields: { bidCount: 0 } }],
  ["ninth region", { fields: { askCount: 9 } }],
  [
    "all regions",
    { fields: { askCount: 8, bidCount: 8, asks: full, bids: full } },
  ],
  [
    "repeated endpoint",
    { fields: { askCount: 2, asks: regions(10n, 0n, 0n) } },
  ],
  [
    "offset below prior",
    { fields: { askCount: 2, asks: regions(11n, 8n, 0n) } },
  ],
  ["offset at prior", { fields: { askCount: 2, asks: regions(11n, 9n, 0n) } }],
  [
    "end price limit",
    { fields: { askCount: 2, asks: regions(12n, 999000n, 1000n) } },
  ],
  [
    "end price above",
    { fields: { askCount: 2, asks: regions(12n, 999001n, 1000n) } },
  ],
  [
    "offset above",
    { fields: { askCount: 2, asks: regions(11n, 1000001n, 0n) } },
  ],
  ["slope above", { fields: { askCount: 2, asks: regions(11n, 9n, 1001n) } }],
  [
    "wide region",
    { fields: { askCount: 2, asks: regions(100000000n, 9n, 1000n) } },
  ],
  ["wrong book", { wrongBook: true }],
  ["wrong price", { wrongPrice: true }],
  ["no signature", { signer: false }],
  ["extra account", { count: 5 }],
];
for (const len of [
  8, 39, 40, 107, 108, 536, 537, 568, 569, 576, 577, 578, 1040,
])
  createCases.push(["length " + len, { len }]);
for (const count of [0, 1, 2, 3])
  createCases.push(["count " + count, { count }]);

const deep = ladder.map((row, i) =>
  i ? row : { ...row, endLots: 100000000n },
);
const bothSides = {
  bids: deep,
  asks: deep,
  longCap: 100000000n,
  shortCap: 100000000n,
};
const eight = ladder.map((_, i) => ({
  endLots: BigInt(3 * (i + 1)),
  offset: BigInt(i * 5),
  slope: 2n,
}));
const eightSides = {
  ...bothSides,
  bids: eight,
  asks: eight,
  bidCount: 8,
  askCount: 8,
};
const quoteCases: [string, Case][] = [
  ["one lot", {}],
  ["unknown side", { side: 2 }],
  ["empty", { lots: 0n }],
  ["quantity over depth", { lots: 11n }],
  ["fully consumed", { consumed: 10n }],
  ["consumed above bounds", { consumed: 100000001n }],
  ["inventory above cap", { inventory: 100000001n }],
  ["inventory minimum", { inventory: -(1n << 63n) }],
  ["invalid version", { version: 0 }],
  ["different domain", { noDomain: true }],
  ["different market", { noMarket: true }],
  ["different capital", { noCapital: true }],
  ["different book capital seed", { otherBookSeed: true }],
  ["different id", { id: 2 }],
  ["stale request", { expectedEpoch: 1n }],
  ["stale price epoch", { priceEpoch: 1n }],
  ["unpublished", { sequence: 0n }],
  ["full sequence", { sequence: max }],
  ["zero anchor", { anchor: 0n }],
  ["anchor above", { anchor: 1000001n }],
  ["slot limit", { slot: now + 100n }],
  ["slot expired", { slot: now + 101n }],
  ["slot earlier", { slot: now - 1n }],
  ["time limit", { time: now + 120n }],
  ["time expired", { time: now + 121n }],
  ["time earlier", { time: now - 1n }],
  ["signed time boundary", { time: 0n, priceTime: -120n }],
  ["signed time overflow", { time: (1n << 63n) - 1n, priceTime: -(1n << 63n) }],
  ["disabled", { mode: 0 }],
  ["reduce only flat", { mode: 3 }],
  ["zero ttl", { ttlSlots: 0 }],
  ["unsupported ttl", { ttlSlots: 801 }],
  ["max ttl", { ttlSlots: 800, slot: now + 800n }],
  ["empty ask", { fields: { asks: empty, askCount: 0 } }],
  ["bad opposite side", { bidEnd: 100000001n }],
  ["nonzero padding", { fields: { bids: eight } }],
  ["unlinked price", { link: false }],
  ["wrong price", { wrongPrice: true }],
  ["wrong book", { wrongBook: true }],
  ["book version", { staleBook: true }],
  ["price version", { stalePrice: true }],
  ["trailing book", { bookSize: 620 }],
  ["trailing price", { priceSize: 83 }],
  ["short book", { bookSize: 618 }],
  ["short price", { priceSize: 81 }],
];
for (const side of [0, 1]) {
  const sign = side ? -1n : 1n;
  const anchor = side ? 1n : 1000000n;
  const add = (label: string, options: Case) =>
    quoteCases.push([label + " " + side, { side, ...options }]);
  add("full depth", { lots: 10n });
  add("partial last region", { consumed: 9n });
  add("reduce to flat", { mode: 3, inventory: sign * 4n, lots: 4n });
  add("reduce past flat", { mode: 3, inventory: sign * 4n, lots: 5n });
  add("reduce wrong direction", { mode: 3, inventory: -sign * 4n });
  add("reject at cap", { inventory: -sign * 10n });
  add("single headroom", { inventory: -sign * 9n });
  add("price limit", { anchor });
  add("max gross", { anchor: 1000000n, fields: bothSides, lots: 100000000n });
  add("max distance with zero tick", {
    fields: { ...bothSides, target: -sign * 100000000n },
    inventory: sign * 100000000n,
    lots: 100000000n,
  });
  add("wide skew", {
    fields: { ...bothSides, target: -sign * 100000000n, skewTick: 1000n },
    inventory: sign * 100000000n,
  });
  add("last marginal outside", { anchor, lots: 2n, fields: eightSides });
  add("first marginal outside", {
    anchor: side ? 1000000n : 1n,
    inventory: sign * 3n,
    lots: 5n,
    fields: { skewTick: 2n },
  });
  add("eight regions", { fields: eightSides, lots: 24n });
  const longLadder = [
    { endLots: 5000n, offset: 7n, slope: 1n },
    { endLots: 10000n, offset: 5100n, slope: 2n },
    ...empty.slice(2),
  ];
  for (const lots of [4096n, 4097n, 7500n]) {
    add("large partial regions " + lots, {
      lots,
      consumed: 2301n,
      anchor: 50000n,
      inventory: sign * 4110n,
      fields: {
        ...bothSides,
        bids: longLadder,
        asks: longLadder,
        bidCount: 2,
        askCount: 2,
        target: sign * 400n,
        skewStep: 11n,
        skewTick: 13n,
      },
    });
  }
  add("large negative adjustment", {
    lots: 10000000n,
    inventory: sign * 100000000n,
    anchor: 500000n,
    fields: { ...bothSides, skewStep: 1000n, skewTick: 3n },
  });
  for (let i = 0; i < 8; i++) {
    for (const extra of [0, 2]) {
      const consumed = BigInt(3 * i + extra);
      add("skew at " + consumed, {
        inventory: sign * 8n,
        consumed,
        lots: 24n - consumed,
        fields: {
          ...eightSides,
          target: sign * 2n,
          skewStep: 3n,
          skewTick: 7n,
        },
      });
    }
  }
}
for (const len of [8, 117, 141, 142, 143, 420])
  quoteCases.push(["length " + len, { len }]);
for (const count of [0, 1, 3]) quoteCases.push(["count " + count, { count }]);

const manageCases: [string, Case][] = [
  ["rotate", {}],
  ["remove updater", { noUpdater: true }],
  ["remove with expiry", { noUpdater: true, expiry: 1n }],
  ["first valid expiry", { expiry: now + 1n }],
  ["expire now", { expiry: now }],
  ["expired", { expiry: now - 1n }],
  ["last expiry", { slot: max - 1n, expiry: max }],
  ["last slot", { slot: max, expiry: max }],
  ["last slot without updater", { slot: max, noUpdater: true }],
  ["negative Unix time", { time: -(1n << 63n) }],
  ["different epoch", { expectedEpoch: 1n }],
  ["last update", { epoch: max - 1n }],
  ["full epoch", { epoch: max }],
  ["stale before shape", { expectedEpoch: 1n, mode: 2 }],
  ["shape before expiry", { mode: 2, expiry: now }],
  ["shape before overflow", { epoch: max, mode: 2 }],
  ["expiry before overflow", { epoch: max, expiry: now }],
  ["version", { staleBook: true }],
  ["wrong book", { wrongBook: true }],
  ["controller is not a transaction signer", { direct: true }],
  ["unrelated signer", { direct: true, otherController: true }],
  ["missing owner signature", { direct: true, signer: false }],
  ["disabled", { mode: 0 }],
  ["both ladders", { mode: 3, fields: eightSides }],
  ["bad mode", { mode: 2 }],
  ["zero ttl", { ttlSlots: 0 }],
  ["one slot", { ttlSlots: 1 }],
  ["ttl at cap", { ttlSlots: 800 }],
  ["ttl past cap", { ttlSlots: 801 }],
  ["min target", { fields: { target: -100000000n } }],
  ["max target", { fields: { target: 100000000n } }],
  ["target below min", { fields: { target: -100000001n } }],
  ["target above max", { fields: { target: 100000001n } }],
  ["zero step", { fields: { skewStep: 0n } }],
  ["too large tick", { fields: { skewTick: 1001n } }],
  ["zero depth", { bidEnd: 0n }],
  ["full depth", { bidEnd: 100000000n }],
  ["excess depth", { bidEnd: 100000001n }],
  ["missing both sides", { fields: { bidCount: 0, askCount: 0 } }],
  ["nonzero padding", { fields: { bids: eight } }],
  ["too many regions", { fields: { askCount: 9 } }],
  [
    "end regression",
    {
      fields: {
        ...eightSides,
        asks: eight.map((r, i) => (i === 7 ? { ...r, endLots: 21n } : r)),
      },
    },
  ],
  [
    "marginal regression",
    {
      fields: {
        ...eightSides,
        bids: eight.map((r, i) => (i === 7 ? { ...r, offset: 33n } : r)),
      },
    },
  ],
];
for (const len of [8, 15, 16, 444, 445, 477, 484, 486, 512])
  manageCases.push(["length " + len, { len }]);
const clearing = address("CgLT2AgsUKz5jwJLrKw2FbjKpFAecbXM32Kxap4wBF8p");
const [controller] = await getProgramDerivedAddress({
  programAddress: clearing,
  seeds: ["maker_ctrl", new Uint8Array(bytes(capital))],
});
const caller = manage
  ? artifact(process.argv[5], "onchain-lean/program/manage.sha256", "caller")
  : undefined;

function resize(data: ArrayLike<number>, size: number) {
  const buf = Buffer.alloc(size, 0xa5);
  Buffer.from(data).copy(buf);
  return buf;
}

for (const [index, program] of programs.entries()) {
  const name = index === 0 ? "maker-a" : "maker-b";
  const rust = artifact(
    join(process.argv[2], name + ".so"),
    "onchain-lean/pilots/rust.sha256",
    name,
  );
  for (const [label, o] of manage
    ? manageCases
    : create
      ? createCases
      : quote
        ? quoteCases
        : cases) {
    const nested = manage && !o.direct;
    const ctrl = o.otherController ? stranger.address : controller;
    const cap = (create && o.noCapital) || o.otherBookSeed ? zero : capital;
    const [bound, bump] = await getProgramDerivedAddress({
      programAddress: program,
      seeds: [
        "book",
        new Uint8Array(bytes(owner.address)),
        new Uint8Array(bytes(cap)),
      ],
    });
    const book = o.wrongBook ? key(61) : bound;
    const [valid, pb] = await getProgramDerivedAddress({
      programAddress: program,
      seeds: ["price", new Uint8Array(bytes(book))],
    });
    const price = o.wrongPrice ? key(62) : valid;
    const actor = o.actor ?? owner,
      slot = o.slot ?? now,
      time = o.time ?? now;
    const epoch = o.epoch ?? 2n,
      sequence = o.sequence ?? 4n;
    const curve = {
      ...shape,
      mode: o.mode ?? shape.mode,
      ttlSlots: o.ttlSlots ?? shape.ttlSlots,
      bids: ladder.map((r, i) =>
        i === 0 ? { ...r, endLots: o.bidEnd ?? r.endLots } : r,
      ),
      ...o.fields,
    };
    const bookData = resize(
      maker.getBookEncoder().encode({
        version: o.staleBook ? 2 : 1,
        bump,
        owner: owner.address,
        domain,
        market,
        capital,
        id: 1,
        updater: manage
          ? stranger.address
          : o.noUpdater
            ? zero
            : updater.address,
        expirySlot: o.noUpdater ? 0n : (o.expiry ?? now + 50n),
        structuralEpoch: epoch,
        shape: manage ? shape : curve,
      }),
      o.bookSize ?? 619,
    );
    const priceData = resize(
      maker.getPriceEncoder().encode({
        version: o.stalePrice ? 2 : 1,
        bump: pb,
        book: o.link === false ? key(77) : book,
        structuralEpoch: quote ? (o.priceEpoch ?? epoch) : 1n,
        sequence,
        anchor: quote ? (o.anchor ?? 500n) : 500n,
        slot: quote ? now : 2n,
        time: quote ? (o.priceTime ?? now) : 2n,
      }),
      o.priceSize ?? 82,
    );
    function bank(elf: Buffer) {
      const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
      svm.addProgram(program, elf);
      if (nested && caller) svm.addProgram(clearing, caller);
      if (o.otherController)
        fundLocalWallet(svm, stranger.address, lamports(1000000000n));
      const bookRent = svm.minimumBalanceForRentExemption(619n);
      const cost = bookRent + svm.minimumBalanceForRentExemption(82n);
      const base = svm.minimumBalanceForRentExemption(0n);
      const balances = {
        "short book": bookRent - 1n,
        "short price": cost - 1n,
        exact: cost,
        "one left": cost + 1n,
        "below base": cost + base - 1n,
        "at base": cost + base,
      };
      const balance = o.rent ? balances[o.rent] : 1000000000n;
      fundLocalWallet(svm, payer.address, lamports(1000000000n));
      fundLocalWallet(svm, actor.address, lamports(balance));
      const clock = svm.getClock();
      clock.slot = slot;
      clock.unixTimestamp = time;
      svm.setClock(clock);
      if (create) return svm;
      for (const [address, data] of [
        [book, bookData],
        [price, priceData],
      ] as const) {
        const space = BigInt(data.length);
        svm.setAccount({
          address,
          programAddress: program,
          executable: false,
          data,
          space,
          lamports: lamports(svm.minimumBalanceForRentExemption(space)),
        });
      }
      return svm;
    }
    const a = bank(rust),
      b = bank(lean);
    const action = manage
      ? {
          accounts: [
            { address: owner.address, role: 2 as const },
            {
              address: ctrl,
              role: o.otherController ? (2 as const) : (0 as const),
            },
            { address: book, role: 1 as const },
            ...(nested ? [{ address: program, role: 0 as const }] : []),
          ],
          data: maker.getManageInstructionDataEncoder().encode({
            expectedEpoch: o.expectedEpoch ?? epoch,
            shape: curve,
            updater: o.noUpdater ? zero : updater.address,
            expiry: o.expiry ?? (o.noUpdater ? 0n : now + 50n),
          }),
        }
      : create
        ? maker.getCreateBookInstruction(
            {
              owner,
              book,
              price,
              domain: o.noDomain ? zero : domain,
              market: o.noMarket ? zero : market,
              capital: cap,
              id: 1,
              shape: curve,
              updater: o.noUpdater ? zero : updater.address,
              expiry: o.expiry ?? (o.noUpdater ? 0n : now + 50n),
            },
            { programAddress: program },
          )
        : quote
          ? maker.getQuoteInstruction(
              {
                book,
                price,
                request: {
                  version: o.version ?? 1,
                  domain: o.noDomain ? zero : domain,
                  market: o.noMarket ? zero : market,
                  capital: o.noCapital ? zero : capital,
                  id: o.id ?? 1,
                  structuralEpoch: o.expectedEpoch ?? epoch,
                  side: o.side ?? 0,
                  lots: o.lots ?? 1n,
                  inventory: o.inventory ?? 0n,
                  consumed: o.consumed ?? 0n,
                },
              },
              { programAddress: program },
            )
          : maker.getPublishInstruction(
              {
                actor,
                book,
                price,
                expectedEpoch: o.expectedEpoch ?? epoch,
                expectedSequence: o.expectedSequence ?? sequence,
                anchor: o.anchor ?? 1000n,
              },
              { programAddress: program },
            );
    const accounts: NonNullable<Instruction["accounts"]>[number][] = [
      ...action.accounts,
    ];
    if (o.count === (create ? 5 : quote ? 3 : 4))
      accounts.push({ address: domain, role: 0 });
    if (o.signer === false)
      accounts[0] = { address: actor.address, role: create ? 1 : 0 };
    if (o.writable === false) accounts[2] = { address: price, role: 0 };
    const ix: Instruction = {
      programAddress: nested ? clearing : program,
      accounts: accounts.slice(0, o.count ?? accounts.length),
      data: resize(action.data, o.len ?? action.data.length),
    };
    const signed = await signCanonicalInstructions(
      {
        async getLatestBlockhash() {
          return {
            blockhash: a.latestBlockhash(),
            lastValidBlockHeight: 999999n,
          };
        },
      },
      payer,
      [ix],
      budget,
      quote || o.signer === false || o.count === 0
        ? []
        : o.otherController
          ? [actor, stranger]
          : [actor],
    );
    const wire = signed.transaction.serialize();
    const msg = getCompiledTransactionMessageDecoder().decode(
      getTransactionDecoder().decode(wire).messageBytes,
    );
    assert(
      msg.version === 1 &&
        msg.numInstructions === 1 &&
        wire.length <= 4096 &&
        msg.numStaticAccounts <= 64,
    );
    const keys = msg.staticAccounts;
    assert.equal(
      keys[msg.instructionHeaders[0].programAccountIndex],
      nested ? clearing : program,
    );
    const { instructionData, instructionAccountIndices: indices } =
      msg.instructionPayloads[0];
    const {
      numSignerAccounts: sigs,
      numReadonlySignerAccounts: ro,
      numReadonlyNonSignerAccounts: rest,
    } = msg.header;
    if (nested) {
      assert.deepEqual(
        Array.from(indices, (i) => keys[i]),
        [owner.address, controller, book, program],
      );
      assert(indices[0] < sigs && indices[1] >= sigs);
    }
    // The controller is unsigned on the outer message. The pinned caller derives
    // it from the book and requests precisely one signer in addition to the owner.
    // Compare the nested instruction and all three accounts on both banks.
    function images(svm: LiteSVM) {
      return (nested ? indices.slice(0, 3) : indices).map((i, j) => {
        const q = svm.getAccount(keys[i]),
          signer = i < sigs;
        return {
          address: bytes(keys[i]),
          program: bytes(q.exists ? q.programAddress : zero),
          signer: nested && j === 1 ? true : signer,
          writable: signer ? i < sigs - ro : i < keys.length - rest,
          executable: q.exists && q.executable,
          lamports: String(q.exists ? q.lamports : 0n),
          data: q.exists ? Array.from(q.data) : [],
        };
      });
    }
    const initial = images(a);
    assert.deepEqual(initial, images(b));
    function run(svm: LiteSVM) {
      const tx = svm.sendTransaction(getTransactionDecoder().decode(wire));
      const failed = tx instanceof FailedTransactionMetadata;
      const meta = failed ? tx.meta() : tx;
      function transactionError(failure: FailedTransactionMetadata) {
        const err = failure.err();
        if (typeof err === "object" && "accountIndex" in err) {
          assert.equal(
            err.constructor.name,
            "TransactionErrorInsufficientFundsForRent",
          );
          assert.equal(keys[err.accountIndex], actor.address);
          return "InsufficientFundsForRent";
        }
        return svmInstructionError(failure);
      }
      const error = failed ? transactionError(tx) : null;
      const calls = meta
        .innerInstructions()
        .flat()
        .map((inner) => {
          const ins = inner.instruction();
          return {
            program: bytes(keys[ins.programIdIndex()]),
            accounts: Array.from(ins.accounts(), (i) => bytes(keys[i])),
            data: Array.from(ins.data()),
          };
        });
      const cu = Number(meta.computeUnitsConsumed());
      assert(cu > 0 && cu <= budget.computeUnitLimit);
      if (nested) {
        assert.deepEqual(
          calls,
          [
            {
              program: bytes(program),
              accounts: initial.map((x) => x.address),
              data: Array.from(instructionData),
            },
          ],
          label,
        );
        assert(
          meta
            .logs()
            .some((line) =>
              line.includes("Program " + program + " invoke [2]"),
            ),
          label,
        );
      } else if (!create) assert.equal(calls.length, 0);
      const events = meta
        .logs()
        .filter((x) => x.startsWith("Program data: "))
        .map((x) =>
          Array.from(Buffer.from(x.slice("Program data: ".length), "base64")),
        );
      const post = images(svm);
      if (failed || quote) assert.deepEqual(post, initial, label);
      const result = meta.returnData();
      const reply = Array.from(result.data());
      if (manage) assert.equal(reply.length, 0, label);
      if (quote) {
        assert.deepEqual(events, [], label);
        assert.equal(reply.length, failed ? 0 : 166, label);
        if (!failed)
          assert.deepEqual(
            Array.from(result.programId()),
            bytes(program),
            label,
          );
      }
      return { cu, error, post, events, calls, reply };
    }
    const first = run(a),
      second = run(b);
    assert.deepEqual(
      [second.error, second.post, second.events, second.calls, second.reply],
      [first.error, first.post, first.events, first.calls, first.reply],
      name + " " + label + " " + JSON.stringify([first.error, second.error]),
    );
    console.log(
      JSON.stringify({
        name,
        label,
        nested,
        program: bytes(program),
        accounts: initial,
        ix: Array.from(instructionData),
        slot: String(slot),
        time: String(time),
        pdas: [
          ...(manage
            ? [
                {
                  seeds: [[...Buffer.from("maker_ctrl")], bytes(capital)],
                  address: bytes(controller),
                },
              ]
            : []),
          {
            seeds: [
              [...Buffer.from("book")],
              bytes(owner.address),
              bytes(cap),
              [bump],
            ],
            address: bytes(bound),
          },
          {
            seeds: [[...Buffer.from("price")], bytes(book), [pb]],
            address: bytes(valid),
          },
        ],
        calls: first.calls,
        reply: first.reply,
        base: Number(a.minimumBalanceForRentExemption(0n)),
        rate: Number(
          a.minimumBalanceForRentExemption(1n) -
            a.minimumBalanceForRentExemption(0n),
        ),
        post: first.post,
        error: first.error,
        events: first.events,
        rust: first.cu,
        lean: second.cu,
        size: wire.length,
        keys: keys.length,
      }),
    );
  }
}
