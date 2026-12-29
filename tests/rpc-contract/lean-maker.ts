/** Identical signed v1 publications on two fresh local pricing banks. */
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
const lean = artifact(
  process.argv[3],
  "onchain-lean/program/publish.sha256",
  "publish",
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
};

const cases: [string, Case][] = [
  ["owner", {}],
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
  const [bound, bump] = await getProgramDerivedAddress({
    programAddress: program,
    seeds: [
      "book",
      new Uint8Array(bytes(owner.address)),
      new Uint8Array(bytes(capital)),
    ],
  });
  for (const [label, o] of cases) {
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
    const bookData = resize(
      maker.getBookEncoder().encode({
        version: o.staleBook ? 2 : 1,
        bump,
        owner: owner.address,
        domain,
        market,
        capital,
        id: 1,
        updater: o.noUpdater ? zero : updater.address,
        expirySlot: o.noUpdater ? 0n : (o.expiry ?? now + 50n),
        structuralEpoch: epoch,
        shape: {
          ...shape,
          mode: o.mode ?? shape.mode,
          ttlSlots: o.ttlSlots ?? shape.ttlSlots,
          bids: ladder.map((r, i) =>
            i === 0 ? { ...r, endLots: o.bidEnd ?? r.endLots } : r,
          ),
        },
      }),
      o.bookSize ?? 619,
    );
    const priceData = resize(
      maker.getPriceEncoder().encode({
        version: o.stalePrice ? 2 : 1,
        bump: pb,
        book: o.link === false ? key(77) : book,
        structuralEpoch: 1n,
        sequence,
        anchor: 500n,
        slot: 2n,
        time: 2n,
      }),
      o.priceSize ?? 82,
    );
    function bank(elf: Buffer) {
      const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
      svm.addProgram(program, elf);
      for (const wallet of [payer, actor])
        fundLocalWallet(svm, wallet.address, lamports(1000000000n));
      const clock = svm.getClock();
      clock.slot = slot;
      clock.unixTimestamp = time;
      svm.setClock(clock);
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
    const publish = maker.getPublishInstruction(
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
      ...publish.accounts,
    ];
    if (o.count === 4) accounts.push({ address: domain, role: 0 });
    if (o.signer === false) accounts[0] = { address: actor.address, role: 0 };
    if (o.writable === false) accounts[2] = { address: price, role: 0 };
    const ix: Instruction = {
      programAddress: program,
      accounts: accounts.slice(0, o.count ?? 3),
      data: resize(publish.data, o.len ?? 32),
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
      o.signer === false || o.count === 0 ? [] : [actor],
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
    assert.equal(keys[msg.instructionHeaders[0].programAccountIndex], program);
    const { instructionData, instructionAccountIndices: indices } =
      msg.instructionPayloads[0];
    const {
      numSignerAccounts: sigs,
      numReadonlySignerAccounts: ro,
      numReadonlyNonSignerAccounts: rest,
    } = msg.header;
    function images(svm: LiteSVM) {
      return indices.map((i) => {
        const q = svm.getAccount(keys[i]),
          signer = i < sigs;
        return {
          address: bytes(keys[i]),
          program: bytes(q.exists ? q.programAddress : zero),
          signer,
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
      const error = failed ? svmInstructionError(tx) : null;
      const calls = meta.innerInstructions().flat().length;
      const cu = Number(meta.computeUnitsConsumed());
      assert(cu > 0 && cu <= budget.computeUnitLimit);
      assert.equal(calls, 0);
      const events = meta
        .logs()
        .filter((x) => x.startsWith("Program data: "))
        .map((x) =>
          Array.from(Buffer.from(x.slice("Program data: ".length), "base64")),
        );
      const post = images(svm);
      if (failed) assert.deepEqual(post, initial, label);
      return { cu, error, post, events };
    }
    const first = run(a),
      second = run(b);
    assert.deepEqual(
      [second.error, second.post, second.events],
      [first.error, first.post, first.events],
      name + " " + label + " " + JSON.stringify([first.error, second.error]),
    );
    console.log(
      JSON.stringify({
        name,
        label,
        program: bytes(program),
        accounts: initial,
        ix: Array.from(instructionData),
        slot: String(slot),
        time: String(time),
        pdas: [
          {
            seeds: [
              [...Buffer.from("book")],
              bytes(owner.address),
              bytes(capital),
              [bump],
            ],
            address: bytes(bound),
          },
          {
            seeds: [[...Buffer.from("price")], bytes(book), [pb]],
            address: bytes(valid),
          },
        ],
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
