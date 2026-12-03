import { getV03MarginDecoder, getV03IsolatedDecoder } from "@rivalt/sdk/v03-preparation";
import { clearingSchema } from "./v03-profile.js";
/** Fund, allocate and retire a registered maker against the actual SPL vault and approved binary. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import {
  address,
  getAddressDecoder,
  getAddressEncoder,
  getProgramDerivedAddress,
  type Address,
  type Instruction,
  type ReadonlyUint8Array,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import {
  getCreateAccountInstruction,
  getTransferSolInstruction,
} from "@solana-program/system";
import {
  getInitializeAccount3Instruction,
  getMintToInstruction,
  getTokenDecoder,
  TOKEN_PROGRAM_ADDRESS,
} from "@solana-program/token";
import * as v from "@rivalt/sdk/v03";
import * as m from "@rivalt/sdk/v03-maker";
import { fixtureKey, payerKey } from "./harness.js";
import { openCanonicalRpcHarness } from "./canonical-rpc-harness.js";
import type { ExpectedInstructionError } from "./instruction-errors.js";

const parent = process.env.RIVALT_RUN_DIR!;
const custody = JSON.parse(readFileSync(parent + "/custody.json", "utf8"));
const dir = parent + "/funded-lane";
mkdirSync(dir);
const localActor = (role: string) =>
  Keypair.fromSeed(
    createHash("sha256")
      .update("rivalt/v0.3/local-only/" + role)
      .digest(),
  );
const governance = await localActor("governance"),
  mint = (await localActor("mint")).address;
const payer = await payerKey(),
  owner = await fixtureKey("v03-lane-owner"),
  wallet = await fixtureKey("v03-lane-wallet");
const domain = address(custody.identities.domain),
  vault = address(custody.identities.vault);
const program = v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
  producer = m.RIVALT_V03_MAKER_PROGRAM_ADDRESS;
const enc = getAddressEncoder(),
  u32 = (n: number) => {
    const b = Buffer.alloc(4);
    b.writeUInt32LE(n);
    return b;
  };
const pda = async (
  programAddress: Address,
  ...seeds: (string | ReadonlyUint8Array)[]
) => (await getProgramDerivedAddress({ programAddress, seeds }))[0];
const id = 11,
  zero = new Uint8Array(2);
const [market] = await v.findMarketPda({ id: 0 }),
  [margin] = await v.findMarginPda({ owner: owner.address, id });
const protocol = await pda(program, "cfg"),
  registration = await pda(program, "maker", u32(id)),
  budget = await pda(program, "exposure_cap", u32(0), zero);
const position = await pda(program, "iso", enc.encode(margin), u32(0), zero),
  lane = await pda(program, "maker_cap", u32(id), u32(0), zero);
const book = await pda(
    producer,
    "book",
    enc.encode(owner.address),
    enc.encode(position),
  ),
  price = await pda(producer, "price", enc.encode(book));
const ledger = await pda(program, "cash", zero, zero),
  vaultAuthority = await pda(program, "vault_auth", zero, zero);
const { h, checks, flush, ws } = await openCanonicalRpcHarness(
  process.env.RIVALT_RPC_URL!,
  process.env.RIVALT_WS_URL!,
  dir,
  { instructionConformance: () => false, deferFinality: true },
);
const raw = async (key: Address) => {
  const b = await h.read(key);
  assert(b, key);
  return b;
};
const bytes = async () =>
  Promise.all(
    [
      margin,
      position,
      lane,
      registration,
      budget,
      ledger,
      vault,
      wallet.address,
      book,
      price,
    ].map((k) => h.read(k)),
  );
const balances = async () => {
  const root = await h.read(margin),
    ip = await h.read(position),
    token = await h.read(wallet.address);
  return [
    token ? getTokenDecoder().decode(token).amount : 0n,
    getTokenDecoder().decode(await raw(vault)).amount,
    v.getCashLedgerDecoder().decode(await raw(ledger)).activeAtoms,
    root ? getV03MarginDecoder(clearingSchema).decode(root).cash : 0n,
    ip ? getV03IsolatedDecoder(clearingSchema).decode(ip).cash : 0n,
  ];
};
const send = async (
  label: string,
  ix: Instruction[],
  signers: Keypair[] = [],
  expected?: ExpectedInstructionError,
) => {
  const before = expected === undefined ? null : await bytes();
  await h.send(label, ix, signers, expected);
  if (before) assert.deepEqual(await bytes(), before, label);
  const [, physical, allocated, root, ip] = await balances();
  assert.equal(allocated, root + ip, label);
  assert.equal(physical, allocated + 7n, label);
};
try {
  const start = Date.now();
  const programData = getAddressDecoder().decode(
    (await raw(producer)).subarray(4, 36),
  );
  const approvedHash = createHash("sha256")
    .update(await raw(programData))
    .digest();
  const enroll = {
    governance,
    owner,
    protocol,
    domain,
    margin,
    registration,
    producer,
    programData,
    id,
    approvedHash,
  };
  await send("fund lane owner", [
    getTransferSolInstruction({
      source: payer,
      destination: owner.address,
      amount: 200_000_000n,
    }),
  ]);
  await send(
    "mint maker collateral",
    [
      getCreateAccountInstruction({
        payer,
        newAccount: wallet,
        lamports: await h.rent(165),
        space: 165n,
        programAddress: TOKEN_PROGRAM_ADDRESS,
      }),
      getInitializeAccount3Instruction({
        account: wallet.address,
        mint,
        owner: owner.address,
      }),
      getMintToInstruction({
        mint,
        token: wallet.address,
        mintAuthority: payer,
        amount: 1000n,
      }),
    ],
    [wallet],
  );
  await send(
    "refuse incorrect producer digest",
    [
      v.getRegisterMakerInstruction({
        ...enroll,
        approvedHash: new Uint8Array(32),
      }),
    ],
    [governance, owner],
    6015,
  );
  await send(
    "register isolated maker",
    [v.getRegisterMakerInstruction(enroll)],
    [governance, owner],
  );
  const registered = v
    .getMakerRegistrationDecoder()
    .decode(await raw(registration));
  assert.deepEqual(Buffer.from(registered.approvedHash), approvedHash);
  assert.equal(registered.active, 1);
  assert.equal(getV03MarginDecoder(clearingSchema).decode(await raw(margin)).kind, 1);
  assert.equal(await h.read(lane), null);
  const cash = {
    owner,
    domain,
    margin,
    ledger,
    vaultAuthority,
    vault,
    mint,
    wallet: wallet.address,
  };
  await send(
    "deposit maker SPL collateral",
    [v.getDepositInstruction({ ...cash, amount: 1000n })],
    [owner],
  );
  const levels = Array.from({ length: 8 }, (_, i) => ({
    endLots: i === 0 ? 8n : 0n,
    offset: 0n,
    slope: 0n,
  }));
  const shape = {
    mode: 1,
    ttlSlots: 800,
    target: 0n,
    skewStep: 1n,
    skewTick: 0n,
    longCap: 8n,
    shortCap: 8n,
    bidCount: 1,
    askCount: 1,
    bids: levels,
    asks: levels,
  };
  await send(
    "create book for canonical maker capital",
    [
      m.getCreateBookInstruction({
        owner,
        book,
        price,
        capital: position,
        domain,
        market,
        id,
        shape,
        updater: owner.address,
        expiry: 1000000n,
      }),
    ],
    [owner],
  );
  await send(
    "establish eight-lot market budget",
    [
      v.getInitializeExposureBudgetInstruction({
        governance,
        protocol,
        market,
        budget,
        maximum: 8n,
        makerStressBps: 200,
      }),
    ],
    [governance],
  );
  const open = {
    budget,
    governance,
    owner,
    protocol,
    registration,
    margin,
    market,
    position,
    lane,
    producer,
    programData,
    book,
    price,
    amount: 600n,
    baseLimit: 8n,
  };
  await send(
    "refuse unpublished lane",
    [v.getOpenMakerLaneInstruction(open)],
    [governance, owner],
    6014,
  );
  await send(
    "publish registered maker price",
    [
      m.getPublishInstruction({
        actor: owner,
        book,
        price,
        expectedEpoch: 1n,
        expectedSequence: 0n,
        anchor: 1000n,
      }),
    ],
    [owner],
  );
  await send(
    "refuse wrong linked program data",
    [v.getOpenMakerLaneInstruction({ ...open, programData: producer })],
    [governance, owner],
    2001,
  );
  await send(
    "refuse unbacked allocation",
    [v.getOpenMakerLaneInstruction({ ...open, amount: 1001n })],
    [governance, owner],
    6009,
  );
  await send(
    "refuse zero cap",
    [v.getOpenMakerLaneInstruction({ ...open, baseLimit: 0n })],
    [governance, owner],
    6009,
  );
  await send(
    "refuse cap above market budget",
    [v.getOpenMakerLaneInstruction({ ...open, baseLimit: 9n })],
    [governance, owner],
    6011,
  );
  await send(
    "fund maker lane",
    [v.getOpenMakerLaneInstruction(open)],
    [governance, owner],
  );
  assert.deepEqual(await balances(), [0n, 1007n, 1000n, 400n, 600n]);
  assert.equal(
    v.getExposureBudgetDecoder().decode(await raw(budget)).assigned,
    8n,
  );
  const live = v.getMakerLaneDecoder().decode(await raw(lane));
  assert.deepEqual(
    [
      live.registration,
      live.position,
      live.book,
      live.price,
      live.baseLimit,
      live.active,
    ],
    [registration, position, book, price, 8n, 1],
  );
  const changeCap = {
    governance,
    protocol,
    market,
    budget,
    expectedRevision: 1n,
    maximum: 8n,
    makerStressBps: 201,
  };
  await send(
    "refuse budget below committed maker capacity",
    [v.getConfigureExposureBudgetInstruction({ ...changeCap, maximum: 7n })],
    [governance],
    6011,
  );
  await send(
    "update authoritative maker stress rate",
    [v.getConfigureExposureBudgetInstruction(changeCap)],
    [governance],
  );
  await send(
    "refuse stale stress revision",
    [v.getConfigureExposureBudgetInstruction(changeCap)],
    [governance],
    6011,
  );
  const configured = v.getExposureBudgetDecoder().decode(await raw(budget));
  assert.deepEqual(
    [configured.makerStressBps, configured.riskRevision, configured.assigned],
    [201, 2n, 8n],
  );
  const controller = await pda(program, "maker_ctrl", enc.encode(position));
  const manage = {
    owner,
    registration,
    lane,
    controller,
    producer,
    programData,
    book,
    expectedEpoch: 1n,
    expectedDepth: 1n,
    ...shape,
    mode: 3,
    updater: owner.address,
    expiry: 1000000n,
  };
  await send(
    "refuse owner substitution for lane governance",
    [v.getManageMakerLaneInstruction({ ...manage, owner: payer })],
    [],
    2001,
  );
  await send(
    "refuse stale clearing depth epoch",
    [v.getManageMakerLaneInstruction({ ...manage, expectedDepth: 2n })],
    [owner],
    6014,
  );
  await send(
    "change maker book via capital-scoped signer",
    [v.getManageMakerLaneInstruction(manage)],
    [owner],
  );
  assert.equal(m.getBookDecoder().decode(await raw(book)).structuralEpoch, 2n);
  assert.equal(
    m.getPriceDecoder().decode(await raw(price)).structuralEpoch,
    1n,
  );
  await send(
    "refuse stale structural price publication",
    [
      m.getPublishInstruction({
        actor: owner,
        book,
        price,
        expectedEpoch: 1n,
        expectedSequence: 1n,
        anchor: 990n,
      }),
    ],
    [owner],
    6003,
  );
  await send(
    "publish under new structural epoch",
    [
      m.getPublishInstruction({
        actor: owner,
        book,
        price,
        expectedEpoch: 2n,
        expectedSequence: 1n,
        anchor: 990n,
      }),
    ],
    [owner],
  );
  const root = { owner, registration, margin },
    retire = v.getRetireMakerLaneInstruction({
      ...root,
      position,
      lane,
      budget,
    });
  await send(
    "refuse trader deallocation of maker capital",
    [
      v.getMoveIsolatedCashInstruction({
        owner,
        margin,
        position,
        amount: 1n,
        toPosition: false,
      }),
    ],
    [owner],
    6006,
  );
  await send(
    "refuse retirement with live lane",
    [v.getRetireMakerInstruction(root)],
    [owner],
    6012,
  );
  await send(
    "rollback retirement before excessive withdrawal",
    [retire, v.getWithdrawInstruction({ ...cash, amount: 1001n })],
    [owner],
    6009,
  );
  await send("retire funded lane", [retire], [owner]);
  assert.deepEqual(await balances(), [0n, 1007n, 1000n, 1000n, 0n]);
  assert.equal(
    v.getExposureBudgetDecoder().decode(await raw(budget)).assigned,
    0n,
  );
  assert.equal(getV03IsolatedDecoder(clearingSchema).decode(await raw(position)).closed, 1);
  const stopped = v.getMakerLaneDecoder().decode(await raw(lane));
  assert.deepEqual(
    [stopped.active, stopped.sequence, stopped.depthEpoch],
    [0, 3n, 3n],
  );
  await send("refuse repeated lane retirement", [retire], [owner], 6014);
  await send(
    "withdraw retired maker collateral",
    [v.getWithdrawInstruction({ ...cash, amount: 1000n })],
    [owner],
  );
  await send(
    "retire empty maker registration",
    [v.getRetireMakerInstruction(root)],
    [owner],
  );
  await send(
    "refuse a second registration retirement",
    [v.getRetireMakerInstruction(root)],
    [owner],
    6014,
  );
  assert.equal(
    v.getMakerRegistrationDecoder().decode(await raw(registration))
      .authorityEpoch,
    2n,
  );
  const final = await balances();
  assert.deepEqual(final, [1000n, 7n, 0n, 0n, 0n]);
  const confirmedElapsedMs = Date.now() - start;
  await flush();
  writeFileSync(
    dir + "/custody.json",
    JSON.stringify(
      {
        backend: "rpc",
        maker: true,
        confirmedElapsedMs,
        balances: final.map(String),
        identities: {
          domain,
          owner: owner.address,
          vault,
          wallet: wallet.address,
          isolated: margin,
          position,
          lane,
        },
        stats: checks,
      },
      null,
      2,
    ),
  );
} finally {
  try {
    await flush();
  } finally {
    ws.close();
  }
}
