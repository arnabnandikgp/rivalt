/** Fork genuine funded accounts from signed RPC and verify the schema binding and exact funding deadline in LiteSVM. */
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import {
  address,
  getTransactionDecoder,
  lamports,
  type Address,
  type Instruction,
} from "@solana/kit";
import type { AddressLookupTableAccount, Keypair } from "@solana/web3.js";
import { LiteSVM, FailedTransactionMetadata } from "litesvm";
import { signCanonicalInstructions } from "@rivalt/sdk";
import {
  assertInstructionError,
  svmInstructionError,
} from "./instruction-errors.js";
import * as c from "@rivalt/sdk/v03";
import * as o from "@rivalt/sdk/v03-test-oracle";
import * as m from "@rivalt/sdk/v03-maker";
import type { WireRpc } from "./wire.js";

export async function verifyDueFunding(input: {
  dir: string;
  rpc: WireRpc;
  order: Instruction;
  tables: AddressLookupTableAccount[];
  payer: Keypair;
  owner: Keypair;
  reporter: Keypair;
  provider: Keypair;
  feed: Address;
  risk: Address;
  price: Address;
  book: Address;
  market: Address;
  domain: Address;
  marketState: Address;
  producer: Address;
  programData: Address;
}) {
  const { rpc, tables, order } = input,
    svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
  svm.addProgramFromFile(
    c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
    process.env.RIVALT_V03_ELF!,
  );
  svm.addProgramFromFile(
    o.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS,
    process.env.RIVALT_V03_ORACLE_ELF!,
  );
  svm.addProgramFromFile(input.producer, process.env.RIVALT_MAKER_A_ELF!);
  const keys = [
    ...new Set([
      ...order.accounts!.map((a) => a.address),
      ...tables.map((t) => t.key.address),
      input.feed,
      input.reporter.address,
      input.provider.address,
      input.payer.address,
      input.programData,
    ]),
  ];
  const response = await rpc.call("getMultipleAccounts", [
    keys,
    { encoding: "base64", commitment: "confirmed" },
  ]);
  for (const [i, raw] of response.value.entries()) {
    assert(raw, keys[i]);
    const bytes = Buffer.from(raw.data[0], "base64");
    svm.setAccount({
      address: keys[i],
      programAddress: address(raw.owner),
      lamports: lamports(BigInt(raw.lamports)),
      data: bytes,
      space: BigInt(bytes.length),
      executable: raw.executable,
    });
  }
  const bytes = (key: Address) => {
    const account = svm.getAccount(key);
    assert(account.exists, key);
    return Buffer.from(account.data);
  };
  const risk = c.getMarketRiskEntryDecoder().decode(bytes(input.risk)),
    feed = o.getLocalMarkDecoder().decode(bytes(input.feed)),
    price = m.getPriceDecoder().decode(bytes(input.price));
  const clock = svm.getClock();
  clock.slot = BigInt(response.context.slot) + 1n;
  clock.unixTimestamp = risk.nextFundingTime - 1n;
  svm.setClock(clock);
  const sign = async (
    ix: Instruction,
    signers: Keypair[],
    lookup: AddressLookupTableAccount[] = [],
  ) => {
    svm.expireBlockhash();
    const b = await signCanonicalInstructions(
      {
        async getLatestBlockhash() {
          return {
            blockhash: svm.latestBlockhash(),
            lastValidBlockHeight: 1_000_000n,
          };
        },
      },
      input.payer,
      [ix],
      {
        computeUnitLimit: 1_400_000,
        heapSize: 256 * 1024,
        loadedAccountsDataSizeLimit: 8 * 1024 * 1024,
      },
      signers,
      lookup,
    );
    return getTransactionDecoder().decode(b.transaction.serialize());
  };
  const submit = async (ix: Instruction, signers: Keypair[]) => {
    const result = svm.sendTransaction(await sign(ix, signers));
    assert(!(result instanceof FailedTransactionMetadata), result.toString());
  };
  await submit(
    o.getPublishInstruction({
      authority: input.reporter,
      feed: input.feed,
      expected: feed.sequence,
      price: risk.price,
      confidence: 0n,
    }),
    [input.reporter],
  );
  await submit(
    c.getRefreshRiskSnapshotInstruction({
      domain: input.domain,
      market: input.market,
      marketState: input.marketState,
      risk: input.risk,
      feed: input.feed,
    }),
    [],
  );
  await submit(
    m.getPublishInstruction(
      {
        actor: input.provider,
        book: input.book,
        price: input.price,
        expectedEpoch: price.structuralEpoch,
        expectedSequence: price.sequence,
        anchor: price.anchor,
      },
      { programAddress: input.producer },
    ),
    [input.provider],
  );
  const tx = await sign(order, [input.owner], tables);
  const preview = svm.simulateTransaction(tx);
  assert(!(preview instanceof FailedTransactionMetadata), preview.toString());
  const states = [
    ...new Set(
      order
        .accounts!.filter(
          (m) => (m.role & 1) !== 0 && m.address !== input.payer.address,
        )
        .map((m) => m.address),
    ),
  ];
  const before = states.map(bytes);
  const original = svm.getAccount(input.risk);
  assert(original.exists);
  const other = Buffer.from(original.data);
  other[8] = 3 - risk.version;
  svm.setAccount({ ...original, data: other });
  const wrongSchema = svm.simulateTransaction(tx);
  assert(wrongSchema instanceof FailedTransactionMetadata);
  assertInstructionError(
    svmInstructionError(wrongSchema),
    6004,
    "foreign financial account schema",
  );
  assert.deepEqual(states.map(bytes), before);
  svm.setAccount(original);
  clock.unixTimestamp = risk.nextFundingTime;
  clock.slot += 1n;
  svm.setClock(clock);
  const refused = svm.sendTransaction(tx);
  assert(refused instanceof FailedTransactionMetadata);
  assertInstructionError(
    svmInstructionError(refused),
    6019,
    "signed order crosses the funding boundary",
  );
  assert.deepEqual(states.map(bytes), before);
  writeFileSync(
    input.dir + "/funding-boundary-svm.json",
    JSON.stringify(
      {
        sourceSlot: response.context.slot,
        validAt: String(risk.nextFundingTime - 1n),
        refusedAt: String(risk.nextFundingTime),
        error: 6019,
        accountsCompared: states.length,
        rejectedSchema: 3 - risk.version,
      },
      null,
      2,
    ),
  );
}
