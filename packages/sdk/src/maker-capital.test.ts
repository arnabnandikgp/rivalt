import {
  AccountRole,
  createNoopSigner,
  createSolanaRpc,
  getAddressDecoder,
} from "@solana/kit";
import { expect, test } from "vitest";
import { rivaltV03ClearingProgram } from "./generatedUnified/index.js";

test("maker plugin instructions forward optional witnesses with the intended privileges", async () => {
  const key = (n: number) =>
    getAddressDecoder().decode(new Uint8Array(32).fill(n));
  const owner = createNoopSigner(key(1));
  const unused = () => {
    throw Error("Instruction construction must be offline");
  };
  const { instructions } = rivaltV03ClearingProgram()({
    payer: owner,
    rpc: createSolanaRpc("http://localhost:8899"),
    planTransaction: unused,
    planTransactions: unused,
    sendTransaction: unused,
    sendTransactions: unused,
  }).rivaltV03Clearing;
  const lane = {
    owner,
    budget: key(2),
    registration: key(3),
    margin: key(4),
    lane: key(5),
    position: key(6),
  };
  const risk = key(7),
    page = key(8),
    residual = key(9);
  const account = (address: ReturnType<typeof key>, role: AccountRole) => ({
    address,
    role,
  });
  const adjust = await instructions.adjustMakerCapital({
    ...lane,
    domain: key(10),
    layout: key(11),
    record: key(12),
    amount: 1n,
    toLane: false,
    expectedMarginSequence: 1n,
    expectedRecordSequence: 2n,
    readonlyWitnesses: [risk],
    writableWitnesses: [page],
  });
  expect(adjust.accounts.slice(9)).toEqual([
    account(risk, AccountRole.READONLY),
    account(page, AccountRole.WRITABLE),
  ]);
  const plain = instructions.releaseFlatMakerCapital(lane);
  expect(plain.accounts).toHaveLength(6);
  expect(
    instructions.releaseFlatMakerCapital({
      ...lane,
      writableWitnesses: [residual],
    }).accounts,
  ).toEqual([...plain.accounts, account(residual, AccountRole.WRITABLE)]);
  const unwind = await instructions.unwindMaker({
    signer: owner,
    budget: lane.budget,
    margin: lane.margin,
    domain: key(10),
    layout: key(11),
    record: key(12),
    signing: key(13),
    market: key(14),
    marketState: key(15),
    feeCounter: key(16),
    risk,
    intent: {
      genesis: new Uint8Array(32),
      schema: 7,
      signatureVersion: 7,
      market: 0,
      buy: true,
      quantity: 1n,
      allIn: 100n,
      maxFee: 1n,
      expectedMarginSequence: 1n,
      expectedSequence: 2n,
      expectedGeneration: 1n,
      nonce: 0n,
      expirySlot: 100n,
      expiryTime: 200n,
      candidates: [
        {
          id: 2,
          authorityEpoch: 1n,
          controlEpoch: 1n,
          shapeEpoch: 1n,
          depthEpoch: 1n,
          exactLots: 1n,
        },
      ],
    },
    readonlyWitnesses: [lane.registration, lane.lane],
    writableWitnesses: [lane.position, page],
  });
  expect(unwind.accounts.slice(11)).toEqual([
    account(lane.registration, AccountRole.READONLY),
    account(lane.lane, AccountRole.READONLY),
    account(lane.position, AccountRole.WRITABLE),
    account(page, AccountRole.WRITABLE),
  ]);
});
