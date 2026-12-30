/** Signed order storage on identical schema-7 clearing banks. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import {
  isOffCurveAddress,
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
import * as c from "@rivalt/sdk/unified";
import { signCanonicalInstructions } from "@rivalt/sdk";
import { fundLocalWallet } from "./local-sol.js";
import { svmInstructionError } from "./instruction-errors.js";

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
const rust = artifact(
  join(process.argv[2], "rivalt_v03_clearing.so"),
  "onchain-lean/pilots/rust.sha256",
  "rivalt_v03_clearing",
);
const program = c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS;
const key = (n: number) =>
  getAddressDecoder().decode(new Uint8Array(32).fill(n));
const bytes = (a: Address) => Array.from(getAddressEncoder().encode(a));
const [payer, owner] = await Promise.all(
  [145, 146].map((n) => Keypair.fromSeed(new Uint8Array(32).fill(n))),
);
const zero = key(0),
  relay = key(211);
const packing = process.argv[4] === "--packed";
const creating = packing || process.argv[4] === "--start";
const suite = packing ? "packed" : creating ? "start" : "order";
const fixture = (name: string) =>
  artifact(
    join(process.argv[3], name + ".so"),
    "onchain-lean/audit/" + suite + "-depth.sha256",
    name,
  );
const direct = fixture(suite + "-direct"),
  nested = fixture(suite + "-nested"),
  caller = fixture(suite + "-caller");
const budget = {
  computeUnitLimit: 1_400_000,
  heapSize: 256 * 1024,
  loadedAccountsDataSizeLimit: 32 * 1024 * 1024,
};

const margin = key(1),
  financial = key(2);
const tag = Buffer.from("orders_v1");
function derive(data: Buffer) {
  if (data.length < 109) return [];
  const seeds = [
    tag,
    data.subarray(10, 42),
    data.subarray(42, 74),
    data.subarray(106, 107),
    data.subarray(9, 10),
  ];
  const raw = createHash("sha256")
    .update(
      Buffer.concat([
        ...seeds,
        Buffer.from(bytes(program)),
        Buffer.from("ProgramDerivedAddress"),
      ]),
    )
    .digest();
  if (!isOffCurveAddress(getAddressDecoder().decode(raw))) return [];
  return [{ seeds: seeds.map((b) => Array.from(b)), address: Array.from(raw) }];
}
type Options = {
  number?: number;
  active?: number;
  length?: number;
  suffix?: number;
  prefix?: number;
  payer?: Address;
  ro?: 0 | 1;
  unsigned?: boolean;
  count?: number;
  extra?: Address | "page";
  beforeExtra?: number;
  repeated?: boolean;
  format?: number;
  wrongOwner?: boolean;
  change?: number;
  nested?: boolean;
  alternate?: boolean;
  surplus?: bigint;
  tail?: boolean;
};
async function close(label: string, o: Options = {}) {
  const number = o.number ?? 0;
  const [addr, bump] = await getProgramDerivedAddress({
    programAddress: program,
    seeds: [
      tag,
      Uint8Array.from(bytes(margin)),
      Uint8Array.from(bytes(financial)),
      Uint8Array.of(number),
    ],
  });
  const data = Buffer.alloc(o.length ?? 6349);
  const header = Buffer.from(
    c.getOrderPageEncoder().encode({
      format: o.format ?? 1,
      bump,
      margin,
      financial,
      payer: o.payer ?? owner.address,
      number,
      active: o.active ?? 0,
    }),
  );
  assert.equal(
    getAddressDecoder().decode(Uint8Array.from(derive(header)[0].address)),
    addr,
  );
  header.copy(data);
  if (o.tail) data.fill(0xa5, 109);
  if (o.change !== undefined) data[o.change] ^= 1;
  let page: Address = addr;
  if (o.alternate) {
    for (let b = bump - 1; b >= 0; b--) {
      data[9] = b;
      const alt = derive(data)[0];
      if (alt) {
        page = getAddressDecoder().decode(Uint8Array.from(alt.address));
        break;
      }
    }
    assert.notEqual(page, addr);
  }
  const pdas = derive(data);
  const baseIx = c.getCloseOrderPageInstruction({ payer: owner, page });
  const accounts = [...baseIx.accounts] as NonNullable<
    Instruction["accounts"]
  >[number][];
  if (o.ro !== undefined)
    accounts[o.ro] = {
      address: accounts[o.ro].address,
      role: o.ro === 0 ? 2 : 0,
    };
  if (o.unsigned) accounts[0] = { address: owner.address, role: 1 };
  if (o.repeated) accounts[1] = accounts[0];
  for (let i = 0; i < (o.beforeExtra ?? 0); i++)
    accounts.push({ address: key(117), role: 0 });
  if (o.extra)
    accounts.push({ address: o.extra === "page" ? page : o.extra, role: 0 });
  if (o.nested) accounts.push({ address: program, role: 0 });
  const ix: Instruction = {
    programAddress: o.nested ? relay : program,
    accounts: accounts.slice(0, o.count),
    data: Buffer.concat([
      Buffer.from(baseIx.data),
      Buffer.alloc(o.suffix ?? 0, 0x47),
    ]).subarray(0, o.prefix),
  };
  function bank(elf: Buffer) {
    const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
    svm.addProgram(program, elf);
    if (o.nested) svm.addProgram(relay, caller);
    for (const signer of [owner, payer])
      fundLocalWallet(svm, signer.address, lamports(1000000000n));
    const space = BigInt(data.length);
    svm.setAccount({
      address: page,
      programAddress: o.wrongOwner ? key(77) : program,
      executable: false,
      space,
      data,
      lamports: lamports(
        svm.minimumBalanceForRentExemption(space) + (o.surplus ?? 0n),
      ),
    });
    return svm;
  }
  return compare(
    label,
    ix,
    bank,
    o.unsigned || o.count === 0 ? [] : [owner],
    pdas,
    2,
  );
}
async function compare(
  label: string,
  ix: Instruction,
  bank: (elf: Buffer) => LiteSVM,
  signers: (typeof owner)[],
  pdas: ReturnType<typeof derive>,
  innerCount: number,
) {
  const a = bank(rust);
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
    signers,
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
  const target = keys[msg.instructionHeaders[0].programAccountIndex];
  assert(target === program || target === relay);
  const height = target === program ? 1 : 2;
  const b = bank(height === 1 ? direct : nested);
  assert.equal(a.latestBlockhash(), b.latestBlockhash());
  const { instructionData, instructionAccountIndices: indices } =
    msg.instructionPayloads[0];
  const {
    numSignerAccounts: sigs,
    numReadonlySignerAccounts: ro,
    numReadonlyNonSignerAccounts: rest,
  } = msg.header;
  if (height === 2) {
    assert.equal(indices.length, innerCount + 1);
    assert.equal(keys[indices[innerCount]], program);
  }
  const slots = height === 2 ? indices.slice(0, innerCount) : indices;
  function images(svm: LiteSVM) {
    return slots.map((i) => {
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
  assert.equal(a.getClock().unixTimestamp, b.getClock().unixTimestamp);
  assert.deepEqual(initial, images(b));
  function run(svm: LiteSVM) {
    const tx = svm.sendTransaction(getTransactionDecoder().decode(wire));
    const failed = tx instanceof FailedTransactionMetadata;
    const meta = failed ? tx.meta() : tx;
    function failure(tx: FailedTransactionMetadata) {
      const err = tx.err();
      if (typeof err === "object" && "accountIndex" in err) {
        assert.equal(
          err.constructor.name,
          "TransactionErrorInsufficientFundsForRent",
        );
        assert.equal(keys[err.accountIndex], keys[indices[0]]);
        return "InsufficientFundsForRent";
      }
      return (err as { err?: () => unknown }).err?.() === 4
        ? "AccountDataTooSmall"
        : svmInstructionError(tx);
    }
    const error = failed ? failure(tx) : null;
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
    assert.deepEqual(
      creating ? calls.slice(0, height - 1) : calls,
      height === 1
        ? []
        : [
            {
              program: bytes(program),
              accounts: initial.map((a) => a.address),
              data: Array.from(instructionData),
            },
          ],
      label,
    );
    assert(
      meta.logs().includes("Program " + program + " invoke [" + height + "]"),
      label,
    );
    const events = meta
      .logs()
      .filter((x) => x.startsWith("Program data: "))
      .map((x) => Array.from(Buffer.from(x.slice(14), "base64")));
    assert.deepEqual(events, [], label);
    assert.equal(meta.returnData().data().length, 0, label);
    const post = images(svm);
    if (failed) assert.deepEqual(post, initial, label);
    return { cu, error, post, calls, events };
  }
  const first = run(a),
    second = run(b);
  assert.deepEqual(second.error, first.error, label);
  assert.deepEqual(second.calls, first.calls, label);
  assert.deepEqual(second.events, first.events, label);
  assert.deepEqual(second.post, first.post, label);
  console.log(
    JSON.stringify({
      label,
      program: bytes(program),
      accounts: initial,
      height,
      time: String(a.getClock().unixTimestamp),
      rate: Number(
        a.minimumBalanceForRentExemption(1n) -
          a.minimumBalanceForRentExemption(0n),
      ),
      base: Number(a.minimumBalanceForRentExemption(0n)),
      ix: Array.from(instructionData),
      pdas,
      post: first.post,
      calls: first.calls,
      events: first.events,
      error: first.error,
      rust: first.cu,
      lean: second.cu,
      size: wire.length,
      keys: keys.length,
    }),
  );
}

type Init = {
  id?: bigint;
  full?: boolean;
  mode?: number;
  kind?: number;
  closed?: number;
  version?: number;
  delegated?: boolean;
  foreign?: boolean;
  expiry?: bigint;
  time?: bigint;
  flags?: number;
  extra?: number;
  count?: number;
  ro?: 0 | 2;
  prefix?: number;
  suffix?: number;
  wrongOwner?: boolean;
  corrupt?: number;
  badOrder?: boolean;
  unsigned?: boolean;
  rent?: "short" | "exact" | "one" | "left";
  nested?: boolean;
  duplicate?: number;
  prior?: number;
};
async function start(label: string, o: Init = {}) {
  const id = o.id ?? 61n;
  const actorKey = o.delegated ? key(44) : owner.address;
  const ident = Buffer.from([39, 0, 0, 0]);
  const mid = [Buffer.from("margin"), Buffer.from(bytes(actorKey)), ident];
  const [ma, bump] = await getProgramDerivedAddress({
    programAddress: program,
    seeds: mid,
  });
  const idbuf = Buffer.alloc(8);
  idbuf.writeBigUInt64LE(id);
  const ord = [Buffer.from("resting"), Buffer.from(bytes(ma)), idbuf];
  const [dst, nonce] = await getProgramDerivedAddress({
    programAddress: program,
    seeds: ord,
  });
  const pdas = [
    { seeds: [...mid.map((x) => Array.from(x)), [bump]], address: bytes(ma) },
    { seeds: [...ord.map((x) => Array.from(x)), [nonce]], address: bytes(dst) },
  ];
  const data = Buffer.alloc(1698);
  Buffer.from(
    c.getMarginEncoder().encode({
      version: o.version ?? 7,
      bump,
      domain: key(33),
      owner: actorKey,
      id: 39,
      mode: o.mode ?? 1,
      kind: o.kind ?? 0,
      homeShard: 0,
      closed: o.closed ?? 0,
      cash: 811n,
      reserved: o.full ? 16n : 0n,
      children: 0,
      sequence: 7n,
      delegate: o.foreign ? key(114) : owner.address,
      delegateExpiry: o.expiry ?? 81n,
      delegateFlags: o.flags ?? 1,
      slots: Array.from({ length: o.full ? 16 : 0 }, (_, i) => ({
        market: i + 1,
        q: 0n,
        basis: 0n,
        checkpoint: 0n,
        trading: 0n,
        funding: 0n,
        generation: BigInt(i + 2),
        reservations: 1n,
        openOrders: 1,
      })),
      liquidationSession: 0n,
    }),
  ).copy(data);
  if (o.corrupt !== undefined) data[o.corrupt] ^= 1;
  const baseIx = c.getInitializeRestingOrderInstruction({
    signer: owner,
    margin: ma,
    order: o.badOrder ? key(58) : dst,
    id,
    systemProgram: zero,
  });
  const accounts = [...baseIx.accounts] as NonNullable<
    Instruction["accounts"]
  >[number][];
  if (o.ro !== undefined)
    accounts[o.ro] = {
      address: accounts[o.ro].address,
      role: o.ro === 0 ? 2 : 0,
    };
  if (o.unsigned) accounts[0] = { address: owner.address, role: 1 };
  if (o.extra !== undefined)
    accounts.push({
      address: o.extra < 4 ? accounts[o.extra].address : key(115),
      role: 0,
    });
  if (o.duplicate !== undefined)
    accounts[o.duplicate] = {
      ...accounts[o.duplicate],
      address: accounts[o.prior ?? 0].address,
    };
  if (o.nested) accounts.push({ address: program, role: 0 });
  const ix: Instruction = {
    programAddress: o.nested ? relay : program,
    accounts: accounts.slice(0, o.count),
    data: Buffer.concat([
      Buffer.from(baseIx.data),
      Buffer.alloc(o.suffix ?? 0, 0x31),
    ]).subarray(0, o.prefix),
  };
  function bank(elf: Buffer) {
    const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
    svm.addProgram(program, elf);
    if (o.nested) svm.addProgram(relay, caller);
    const clock = svm.getClock();
    clock.unixTimestamp = o.time ?? 80n;
    svm.setClock(clock);
    const rent = svm.minimumBalanceForRentExemption(390n);
    const values = {
      short: rent - 1n,
      exact: rent,
      one: rent + 1n,
      left: rent + svm.minimumBalanceForRentExemption(0n),
    };
    fundLocalWallet(
      svm,
      owner.address,
      lamports(o.rent ? values[o.rent] : 1000000000n),
    );
    fundLocalWallet(svm, payer.address, lamports(1000000000n));
    const space = BigInt(data.length);
    svm.setAccount({
      address: ma,
      programAddress: o.wrongOwner ? key(77) : program,
      executable: false,
      space,
      data,
      lamports: lamports(svm.minimumBalanceForRentExemption(space)),
    });
    return svm;
  }
  await compare(
    label,
    ix,
    bank,
    o.unsigned || o.count === 0 ? [] : [owner],
    pdas,
    4,
  );
}
type Packed = {
  number?: number;
  mask?: number;
  sibling?: boolean;
  inactive?: boolean;
  zero?: boolean;
  held?: bigint;
  live?: number;
  candidates?: number;
  risk?: bigint;
  fee?: bigint;
  ro?: 0 | 3;
  unsigned?: boolean;
  delegated?: boolean;
  expiry?: bigint;
  flags?: number;
  prefix?: number;
  suffix?: number;
  count?: number;
  repeat?: number;
  prior?: number;
  nested?: boolean;
  badPosition?: number;
  badMargin?: number;
  badSibling?: number;
  wrongPage?: boolean;
  mode?: number;
  rent?: Init["rent"];
  extra?: boolean;
};
async function packed(label: string, o: Packed = {}) {
  const pdas: ReturnType<typeof derive> = [];
  async function find(...seeds: Buffer[]) {
    const [address, bump] = await getProgramDerivedAddress({
      programAddress: program,
      seeds,
    });
    pdas.push({
      seeds: [...seeds.map((x) => Array.from(x)), [bump]],
      address: bytes(address),
    });
    return { address, bump };
  }
  const actor = o.delegated ? key(44) : owner.address;
  const ma = await find(
    Buffer.from("margin"),
    Buffer.from(bytes(actor)),
    Buffer.from([39, 0, 0, 0]),
  );
  const mk = Buffer.from(bytes(ma.address));
  const pos = await find(
    Buffer.from("iso"),
    mk,
    Buffer.from([11, 0, 0, 0]),
    Buffer.from([3, 0]),
  );
  const pk = Buffer.from(bytes(pos.address));
  const number = o.number ?? 0;
  const page = await find(tag, mk, pk, Buffer.of(number));
  const other = number === 0 ? 1 : 0;
  const sibling = await find(tag, mk, pk, Buffer.of(other));
  const active = o.mask ?? 0;
  const marginData = Buffer.alloc(1698);
  Buffer.from(
    c.getMarginEncoder().encode({
      version: 7,
      bump: ma.bump,
      domain: key(33),
      owner: actor,
      id: 39,
      mode: o.mode ?? 0,
      kind: 0,
      homeShard: 0,
      closed: 0,
      cash: 811n,
      reserved: 0n,
      children: 1,
      sequence: 45n,
      delegate: owner.address,
      delegateExpiry: o.expiry ?? 81n,
      delegateFlags: o.flags ?? 1,
      slots: [],
      liquidationSession: 0n,
    }),
  ).copy(marginData);
  const data = Buffer.alloc(6349);
  Buffer.from(
    c.getOrderPageEncoder().encode({
      format: 1,
      bump: sibling.bump,
      margin: ma.address,
      financial: pos.address,
      payer: key(19),
      number: other,
      active,
    }),
  ).copy(data);
  let reservations = 0n,
    openOrders = 0;
  for (let i = 0; i < 16; i++) {
    const offset = 109 + 390 * i;
    if (!(active & (1 << i))) {
      if (o.inactive) data.fill(0x35, offset, offset + 390);
      continue;
    }
    const risk = o.risk ?? (o.zero ? 0n : BigInt(3 * i + 1)),
      feeLeft = o.fee ?? (o.zero ? 0n : 2n);
    const id = BigInt((4 + i) * 64 + other * 16 + i);
    const row = Buffer.from(
      c.getRestingOrderEncoder().encode({
        version: 7,
        bump: sibling.bump,
        margin: ma.address,
        id,
        financial: pos.address,
        signer: owner.address,
        genesis: new Uint8Array(32),
        signatureVersion: 1,
        market: 11,
        buy: true,
        terms: {
          explicit: false,
          partial: true,
          reduceOnly: false,
          limitPrice: 101n,
          trigger: 0,
          triggerPrice: 0n,
        },
        allIn: 800n,
        expirySlot: 150n,
        expiryTime: 123n,
        candidates: Array.from({ length: o.candidates ?? i % 4 }, (_, j) => ({
          id: j + 1,
          authorityEpoch: 5n,
          controlEpoch: 7n,
          shapeEpoch: 9n,
          depthEpoch: 2n,
          exactLots: 0n,
        })),
        generation: 6n,
        revision: 3n,
        placedLots: 7n,
        placedRisk: risk,
        remaining: 3n,
        risk,
        feeLeft,
        status: 1,
      }),
    );
    assert(row.length <= 390);
    row.copy(data, offset);
    reservations += risk + feeLeft;
    openOrders++;
  }
  const iso = Buffer.from(
    c.getIsolatedEncoder().encode({
      version: 7,
      bump: pos.bump,
      margin: ma.address,
      subId: 3,
      closed: 0,
      cash: 900n,
      core: {
        market: 11,
        q: 0n,
        basis: 0n,
        checkpoint: 0n,
        trading: 0n,
        funding: 0n,
        generation: 6n,
        reservations: o.held ?? reservations,
        openOrders: o.live ?? openOrders,
      },
      fundedRemainder: 0n,
    }),
  );
  if (o.badPosition !== undefined) iso[o.badPosition] ^= 1;
  if (o.badMargin !== undefined) marginData[o.badMargin] ^= 1;
  if (o.badSibling !== undefined) data[o.badSibling] ^= 1;
  const baseIx = c.getInitializeOrderPageInstruction({
    signer: owner,
    margin: ma.address,
    position: pos.address,
    page: o.wrongPage ? key(58) : page.address,
    number,
    systemProgram: zero,
  });
  const accounts = [...baseIx.accounts] as NonNullable<
    Instruction["accounts"]
  >[number][];
  if (o.ro !== undefined)
    accounts[o.ro] = {
      address: accounts[o.ro].address,
      role: o.ro === 0 ? 2 : 0,
    };
  if (o.unsigned) accounts[0] = { address: owner.address, role: 1 };
  if (o.mask !== undefined || o.sibling)
    accounts.push({ address: sibling.address, role: 0 });
  if (o.extra) accounts.push({ address: key(59), role: 0 });
  if (o.repeat !== undefined)
    accounts[o.repeat] = {
      ...accounts[o.repeat],
      address: accounts[o.prior ?? 0].address,
    };
  if (o.nested) accounts.push({ address: program, role: 0 });
  const ix: Instruction = {
    programAddress: o.nested ? relay : program,
    accounts: accounts.slice(0, o.count),
    data: Buffer.concat([
      Buffer.from(baseIx.data),
      Buffer.alloc(o.suffix ?? 0, 0x32),
    ]).subarray(0, o.prefix),
  };
  function bank(elf: Buffer) {
    const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
    svm.addProgram(program, elf);
    if (o.nested) svm.addProgram(relay, caller);
    const clock = svm.getClock();
    clock.unixTimestamp = 80n;
    svm.setClock(clock);
    const rent = svm.minimumBalanceForRentExemption(6349n);
    const values = {
      short: rent - 1n,
      exact: rent,
      one: rent + 1n,
      left: rent + svm.minimumBalanceForRentExemption(0n),
    };
    fundLocalWallet(
      svm,
      owner.address,
      lamports(o.rent ? values[o.rent] : 1000000000n),
    );
    fundLocalWallet(svm, payer.address, lamports(1000000000n));
    function put(address: Address, data: Buffer) {
      const space = BigInt(data.length);
      svm.setAccount({
        address,
        space,
        programAddress: program,
        executable: false,
        lamports: lamports(svm.minimumBalanceForRentExemption(space)),
        data,
      });
    }
    put(ma.address, marginData);
    put(pos.address, iso);
    put(sibling.address, data);
    return svm;
  }
  await compare(
    label,
    ix,
    bank,
    o.unsigned || o.count === 0 ? [] : [owner],
    pdas,
    5,
  );
}
if (packing) {
  for (const number of [0, 1]) {
    await packed("first " + number, { number });
    await packed("nested " + number, { number, nested: true });
    for (const mask of [
      0,
      3,
      0x5555,
      0xaaaa,
      0xffff,
      ...Array.from({ length: 16 }, (_, i) => 1 << i),
    ])
      await packed("sibling " + number + " " + mask, { number, mask });
    await packed("all live zero reserve " + number, {
      number,
      mask: 0xffff,
      zero: true,
    });
    await packed("zero reserve count missing " + number, {
      number,
      mask: 1,
      zero: true,
      live: 0,
    });
    await packed("inactive residue " + number, {
      number,
      mask: 0x401,
      inactive: true,
    });
  }
  await packed("missing count", { live: 1 });
  await packed("missing hold", { held: 1n });
  await packed("one atom short", { mask: 1, held: 2n });
  await packed("one atom long", { mask: 1, held: 4n });
  await packed("missing page", { mask: 3, count: 5 });
  await packed("extra page", { mask: 3, extra: true });
  await packed("number 2", { number: 2 });
  await packed("number 255", { number: 255 });
  await packed("suffix", { suffix: 19 });
  await packed("wrong page", { wrongPage: true });
  await packed("cross", { mode: 1 });
  await packed("unsigned", { unsigned: true });
  await packed("readonly payer", { ro: 0 });
  await packed("readonly page", { ro: 3 });
  await packed("trade grant", { delegated: true });
  await packed("cancel grant", { delegated: true, flags: 2 });
  await packed("expired delegate", { delegated: true, expiry: 80n });
  for (const rent of ["short", "exact", "one", "left"] as const)
    await packed("rent " + rent, { rent });
  for (let prefix = 0; prefix < 9; prefix++)
    await packed("short " + prefix, { prefix });
  for (let count = 0; count < 5; count++)
    await packed("missing " + count, { count });
  for (let repeat = 1; repeat < 5; repeat++)
    for (let prior = 0; prior < repeat; prior++)
      await packed("repeated " + repeat + " " + prior, { repeat, prior });
  for (const badMargin of [0, 8, 9, 42, 74, 79, 82, 151])
    await packed("margin " + badMargin, { badMargin });
  for (const badPosition of [0, 8, 9, 10, 42, 44, 53])
    await packed("position " + badPosition, { badPosition });
  for (const badSibling of [
    0, 8, 9, 10, 42, 106, 107, 109, 117, 118, 119, 151, 159, 307, 366,
  ])
    await packed("sibling byte " + badSibling, { mask: 1, badSibling });
  const max = (1n << 64n) - 1n;
  await packed("exact u64", { mask: 1, risk: max - 1n, fee: 1n });
  await packed("row overflow", { mask: 1, risk: max, fee: 1n, held: 0n });
  await packed("sum overflow", { mask: 3, risk: 1n << 63n, fee: 0n, held: 0n });
} else if (creating) {
  await start("owner");
  await start("all slots reserved", { full: true });
  await start("all slots reserved delegate", {
    full: true,
    delegated: true,
    suffix: 42,
  });
  await start("all slots reserved expired", {
    full: true,
    delegated: true,
    expiry: 80n,
  });
  await start("nested", { nested: true });
  await start("nested delegate", { delegated: true, nested: true });
  await start("owner no grant", { flags: 0, expiry: 0n, foreign: true });
  await start("id zero", { id: 0n });
  await start("id maximum", { id: (1n << 64n) - 1n });
  await start("suffix", { suffix: 42 });
  for (let flags = 0; flags < 8; flags++)
    await start("delegate flags " + flags, { delegated: true, flags });
  for (const [time, expiry] of [
    [80n, 80n],
    [81n, 80n],
    [-1n, 0n],
    [0n, -1n],
    [-2n, -1n],
    [-1n, -2n],
    [-(1n << 63n), (1n << 63n) - 1n],
    [(1n << 63n) - 1n, -(1n << 63n)],
  ]) {
    await start("signed clock " + time + " " + expiry, {
      delegated: true,
      time,
      expiry,
    });
  }
  await start("unknown signer", { delegated: true, foreign: true });
  await start("isolated", { mode: 0 });
  await start("maker", { kind: 1 });
  await start("closed", { closed: 1 });
  await start("version", { version: 6 });
  await start("wrong receiver", { wrongOwner: true });
  await start("wrong record", { badOrder: true });
  for (const corrupt of [0, 9, 42, 74])
    await start("margin byte " + corrupt, { corrupt });
  for (const rent of ["short", "exact", "one", "left"] as const)
    await start("rent " + rent, { rent });
  await start("unsigned", { unsigned: true });
  await start("readonly signer", { ro: 0 });
  await start("readonly order", { ro: 2 });
  for (let extra = 0; extra < 5; extra++)
    await start("extra " + extra, { extra });
  for (let duplicate = 1; duplicate < 4; duplicate++)
    await start("repeat " + duplicate, { duplicate });
  await start("duplicate margin in sys", { duplicate: 3, prior: 1 });
  await start("duplicate margin in dst", { duplicate: 2, prior: 1 });
  await start("duplicate dst in sys", { duplicate: 3, prior: 2 });
  for (let count = 0; count < 4; count++)
    await start("missing " + count, { count });
  for (let prefix = 0; prefix < 16; prefix++)
    await start("short " + prefix, { prefix });
} else {
  await close("drained");
  await close("nested", { nested: true });
  await close("nested-live", { nested: true, active: 1 });
  await close("second", { number: 1, surplus: 71n });
  await close("stored bump", { alternate: true });
  await close("no rows", { length: 109 });
  await close("opaque tail", { tail: true });
  await close("surplus bytes", { length: 6350 });
  await close("stored number", { number: 255 });
  await close("suffix", { suffix: 73 });
  await close("unrelated signer", { payer: key(3) });
  await close("wrong format", { format: 0 });
  await close("owner program", { wrongOwner: true });
  await close("unsigned", { unsigned: true });
  await close("read-only payer", { ro: 0 });
  await close("read-only page", { ro: 1 });
  await close("same account", { repeated: true });
  await close("extra payer", { extra: owner.address });
  await close("extra", { extra: key(113) });
  await close("live all", { active: 65535 });
  for (let i = 0; i < 16; i++) await close("live " + i, { active: 1 << i });
  for (const count of [0, 1]) await close("count " + count, { count });
  for (const length of [0, 1, 7, 8, 108])
    await close("short " + length, { length });
  for (const change of [0, 7, 9, 10, 41, 42, 73, 106])
    await close("byte " + change, { change });
  for (let prefix = 0; prefix < 8; prefix++)
    await close("prefix " + prefix, { prefix });
  await close("extra page", { extra: "page" });
  await close("tail repeats itself", { beforeExtra: 4 });
  for (const beforeExtra of [1, 5, 59])
    await close("late payer " + beforeExtra, {
      extra: owner.address,
      beforeExtra,
    });
  await close("header with deposit", { length: 109, surplus: 10000000000n });
  await close("zero rent excess", { length: 110, number: 1 });
  await close("nonempty alternate", { active: 0x100, alternate: true });
  await close("surplus before occupancy", { extra: key(117), active: 7 });
  await close("payer before occupancy", { payer: key(4), active: 7 });
}
