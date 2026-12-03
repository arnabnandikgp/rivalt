import { clearingSchema } from "./v03-profile.js";
import {
  getV03MarginDecoder,
  getV03IsolatedDecoder,
} from "@rivalt/sdk/v03-preparation";
/** Signed capital lifecycle against the same market budget as three real ordinary makers. */
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { getMintToInstruction } from "@solana-program/token";
import { getTransferSolInstruction } from "@solana-program/system";
import type { Address, Instruction } from "@solana/kit";
import type { Keypair } from "@solana/web3.js";
import * as v from "@rivalt/sdk/v03";
import type { ExpectedInstructionError } from "./instruction-errors.js";
import type { SettlementHarness } from "./v03-fills-rpc.js";

export async function verifyBackstopCapital(c: SettlementHarness) {
  const {
    h,
    main,
    k,
    e,
    root,
    mid,
    zero,
    rec,
    read,
    domain,
    ledger,
    layout,
    protocol,
    wallet,
    owner,
    mint,
    vault,
    vaultAuthority,
    token,
    governance,
    payer,
    dir,
    serialized,
  } = c;
  const market = await k("market", mid),
    budget = await k("exposure_cap", mid, zero);
  const source = await root(owner.address, 60);
  const actor = async (id: number) => {
    const margin = await root(owner.address, id),
      position = await k("iso", e(margin), mid, zero);
    return {
      id,
      margin,
      position,
      capacity: await k("backstop_cap", e(margin), mid),
      record: await rec(position),
    };
  };
  const primary = await actor(61),
    other = await actor(62);
  const capBudget = async () =>
    v.getExposureBudgetDecoder().decode(await read(budget));
  const marginState = async (key: Address) =>
    getV03MarginDecoder(clearingSchema).decode(await read(key));
  const cap = async () =>
    v.getBackstopCapacityDecoder().decode(await read(primary.capacity));
  const ip = async () =>
    getV03IsolatedDecoder(clearingSchema).decode(await read(primary.position));
  const currentLedger = async () =>
    v.getCashLedgerDecoder().decode(await read(ledger));
  const watched = [
    source,
    primary.margin,
    primary.position,
    primary.capacity,
    primary.record,
    other.margin,
    other.position,
    other.capacity,
    ledger,
    vault,
    wallet,
    budget,
    ...c.makers.map((m) => m.lane),
  ];
  const snapshot = () => Promise.all(watched.map((key) => h.read(key)));
  const send = async (
    label: string,
    instructions: Instruction[],
    signers: Keypair[] = [],
    error?: ExpectedInstructionError,
  ) => {
    const before = error === undefined ? null : await snapshot();
    await h.send("portfolio backstop " + label, instructions, signers, error);
    if (before) assert.deepEqual(await snapshot(), before, label);
  };
  const oldBudget = await capBudget();
  const oldAllocated = (await currentLedger()).activeAtoms;
  const initialVault = await token(vault);
  const ordinary = await Promise.all(
    c.makers.map(async (m) =>
      v.getMakerLaneDecoder().decode(await read(m.lane)),
    ),
  );
  assert(ordinary.every((l) => l.active === 1 && l.market === 0));
  assert.equal(
    ordinary.reduce((sum, l) => sum + l.baseLimit, 0n),
    oldBudget.assigned,
  );
  const resize = async (maximum: bigint) =>
    v.getConfigureExposureBudgetInstruction({
      governance,
      protocol,
      market,
      budget,
      expectedRevision: (await capBudget()).riskRevision,
      maximum,
      makerStressBps: oldBudget.makerStressBps,
    });
  const enroll = (b: typeof primary, amount = 60n, maximum = 45n) =>
    v.getRegisterBackstopInstruction({
      governance,
      owner,
      protocol,
      domain,
      market,
      budget,
      source,
      ...b,
      amount,
      maxAbsBase: maximum,
      stressAtoms: 2n,
      cooldownSeconds: 30n,
    });
  const notice = (signer = owner) =>
    v.getRequestBackstopExitInstruction({ owner: signer, ...primary });
  const release = () =>
    v.getReleaseBackstopInstruction({ owner, ...primary, budget });
  await send("fund owner for new PDAs", [
    getTransferSolInstruction({
      source: payer,
      destination: owner.address,
      amount: 100_000_000n,
    }),
  ]);
  await send("mint 100 funded test atoms", [
    getMintToInstruction({
      mint,
      token: wallet,
      mintAuthority: payer,
      amount: 100n,
    }),
  ]);
  const startWallet = await token(wallet);
  await send(
    "deposit 100 into owner's separate source",
    [
      v.getCreateMarginInstruction({
        owner,
        domain,
        margin: source,
        id: 60,
        mode: 0,
      }),
      c.moveDeposit(owner, wallet, source, 100n),
    ],
    [owner],
  );
  assert.deepEqual(
    [
      (await marginState(source)).cash,
      await token(vault),
      (await currentLedger()).activeAtoms,
    ],
    [100n, initialVault + 100n, oldAllocated + 100n],
  );
  await send(
    "ordinary allocations exclude another 45 lots",
    [enroll(primary)],
    [governance, owner],
    6011,
  );
  await send(
    "resize shared market budget",
    [await resize(oldBudget.assigned + 45n)],
    [governance],
  );
  await send(
    "unfunded commitment reverts allocation and PDAs",
    [enroll(primary, 101n)],
    [governance, owner],
    6009,
  );
  await send(
    "register 45 lots and commit 60 funded atoms",
    [enroll(primary)],
    [governance, owner],
  );
  const enrolled = await cap();
  assert.deepEqual(
    [
      enrolled.margin,
      enrolled.position,
      enrolled.market,
      enrolled.maxAbsBase,
      enrolled.reservedBase,
      enrolled.stressAtoms,
      enrolled.exitAfter,
      enrolled.sequence,
      enrolled.active,
    ],
    [primary.margin, primary.position, 0, 45n, 0n, 2n, 0n, 1n, 1],
  );
  assert.deepEqual(
    [
      (await marginState(source)).cash,
      (await marginState(primary.margin)).kind,
      (await ip()).cash,
      (await capBudget()).assigned,
    ],
    [40n, 2, 60n, oldBudget.assigned + 45n],
  );
  await send("prepare verified receiver record", [
    v.getPreparePositionRecordInstruction({
      payer,
      layout,
      margin: primary.margin,
      position: primary.position,
      record: primary.record,
    }),
  ]);
  await send(
    "second backstop cannot reuse that capacity",
    [enroll(other, 10n, 1n)],
    [governance, owner],
    6011,
  );
  await send(
    "cannot reduce budget below ordinary and backstop assignments",
    [await resize(oldBudget.assigned + 44n)],
    [governance],
    6011,
  );
  await send(
    "ordinary allocation path cannot release committed cash",
    [
      v.getMoveIsolatedCashInstruction({
        owner,
        margin: primary.margin,
        position: primary.position,
        amount: 1n,
        toPosition: false,
      }),
    ],
    [owner],
    6006,
  );
  await send("refuse release without notice", [release()], [owner], 6038);
  await send(
    "refuse notice from a different wallet",
    [notice(payer)],
    [],
    "InvalidSeeds",
  );
  await send(
    "late duplicate rolls back first notice",
    [notice(), notice()],
    [owner],
    6038,
  );
  await send("commit owner notice", [notice()], [owner]);
  const noticed = await cap();
  assert.equal(noticed.sequence, 2n);
  assert(noticed.exitAfter > 0n);
  assert.equal((await capBudget()).assigned, oldBudget.assigned + 45n);
  await send("pending notice cannot be renewed", [notice()], [owner], 6038);
  await send("refuse premature release", [release()], [owner], 6038);
  await main.flush();
  await main.rpc.call("surfnet_timeTravel", [
    { absoluteTimestamp: Number(noticed.exitAfter + 1n) * 1000 },
  ]);
  await send(
    "late duplicate release rolls back cash and capacity",
    [release(), release()],
    [owner],
    6005,
  );
  await send(
    "release unencumbered capital after cooldown",
    [release()],
    [owner],
  );
  const end = await cap();
  assert.deepEqual(
    [
      end.active,
      end.sequence,
      (await ip()).closed,
      (await ip()).cash,
      (await marginState(primary.margin)).cash,
      (await marginState(source)).cash,
      (await capBudget()).assigned,
    ],
    [0, 3n, 1, 0n, 60n, 40n, oldBudget.assigned],
  );
  const withdraw = (margin: Address, amount: bigint) =>
    v.getWithdrawInstruction({
      owner,
      domain,
      margin,
      ledger,
      mint,
      vaultAuthority,
      vault,
      wallet,
      amount,
    });
  await send(
    "withdraw original 100 atoms to owner wallet",
    [withdraw(primary.margin, 60n), withdraw(source, 40n)],
    [owner],
  );
  assert.deepEqual(
    [
      await token(wallet),
      await token(vault),
      (await currentLedger()).activeAtoms,
    ],
    [startWallet, initialVault, oldAllocated],
  );
  assert.deepEqual(
    await Promise.all(
      c.makers.map(async (m) =>
        v.getMakerLaneDecoder().decode(await read(m.lane)),
      ),
    ),
    ordinary,
  );
  await send(
    "restore preexisting market budget",
    [await resize(oldBudget.maximum)],
    [governance],
  );
  await main.flush();
  const size = (await read(primary.capacity)).length;
  writeFileSync(
    dir + "/summary.json",
    serialized({
      stats: main.checks,
      source,
      primary,
      domain,
      vault,
      wallet,
      owner: owner.address,
      oldAllocated,
      initialVault,
      ordinaryAssigned: oldBudget.assigned,
      size,
      rent: await h.rent(size),
      startWallet,
      exitAfter: noticed.exitAfter,
    }),
  );
}
