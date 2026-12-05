import { fundLocalWallet } from "./local-sol.js";
/** Real signed SBF publication lifecycle; no financial capital is fabricated or spent. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import {
  address,
  getAddressEncoder,
  getProgramDerivedAddress,
  getTransactionDecoder,
  lamports,
  type Address,
  type Instruction,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { LiteSVM, FailedTransactionMetadata } from "litesvm";
import { signCanonicalInstructions } from "@rivalt/sdk";
import * as maker from "@rivalt/sdk/v03-maker";
import {
  assertInstructionError,
  svmInstructionError,
} from "./instruction-errors.js";
const actor = (role: string) =>
  Keypair.fromSeed(
    createHash("sha256")
      .update("rivalt/v0.3/local-only/" + role)
      .digest(),
  );
const [owner, updater, foreign, domain, market, capital] = await Promise.all(
  ["maker-owner", "updater", "foreign", "domain", "market", "capital"].map(
    actor,
  ),
);
const enc = getAddressEncoder();
const clockTime = 1_800_000_000n;
const rows: Record<string, unknown>[] = [];
for (const [profile, program] of [
  ["maker-a", maker.RIVALT_V03_MAKER_PROGRAM_ADDRESS],
  ["maker-b", address("HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe")],
  ["maker-default", maker.RIVALT_V03_MAKER_PROGRAM_ADDRESS],
] as const) {
  const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
  svm.addProgramFromFile(program, `.local/v03/${profile}/rivalt_v03_maker.so`);
  fundLocalWallet(svm, owner.address, lamports(100_000_000n));
  function clock(slot: bigint, time: bigint) {
    const c = svm.getClock();
    c.slot = slot;
    c.unixTimestamp = time;
    svm.setClock(c);
  }
  clock(100n, clockTime);
  const [book] = await getProgramDerivedAddress({
    programAddress: program,
    seeds: ["book", enc.encode(owner.address), enc.encode(capital.address)],
  });
  const [price] = await getProgramDerivedAddress({
    programAddress: program,
    seeds: ["price", enc.encode(book)],
  });
  const bytes = (key: Address) => {
    const a = svm.getAccount(key);
    return a.exists ? Buffer.from(a.data) : null;
  };
  const sign = (instruction: Instruction, signers: Keypair[] = []) =>
    signCanonicalInstructions(
      {
        async getLatestBlockhash() {
          return {
            blockhash: svm.latestBlockhash(),
            lastValidBlockHeight: 1_000_000n,
          };
        },
      },
      owner,
      [instruction],
      {
        computeUnitLimit: 200_000,
        loadedAccountsDataSizeLimit: 8 * 1024 * 1024,
      },
      signers,
    );
  const send = async (
    label: string,
    instruction: Instruction,
    signers: Keypair[] = [],
    error?: number,
    sealed?: Awaited<ReturnType<typeof sign>>,
  ) => {
    const before = [bytes(book), bytes(price)];
    if (!sealed) svm.expireBlockhash();
    const { transaction, wireBytes } =
      sealed ?? (await sign(instruction, signers));
    const result = svm.sendTransaction(
      getTransactionDecoder().decode(transaction.serialize()),
    );
    if (error !== undefined) {
      assert(result instanceof FailedTransactionMetadata, label);
      assertInstructionError(svmInstructionError(result), error, label);
      assert.deepEqual([bytes(book), bytes(price)], before);
    } else {
      assert(
        !(result instanceof FailedTransactionMetadata),
        label +
          " " +
          (result instanceof FailedTransactionMetadata
            ? result.meta().logs().join("\n")
            : ""),
      );
    }
    const meta =
      result instanceof FailedTransactionMetadata ? result.meta() : result;
    rows.push({
      profile,
      label,
      bytes: wireBytes,
      cu: Number(meta.computeUnitsConsumed()),
      accounts: transaction.message.staticAccountKeys.length,
      writable: transaction.message.staticAccountKeys.filter((_, i) =>
        transaction.message.isAccountWritable(i),
      ).length,
      error: error ?? null,
    });
    return meta;
  };
  const regions = Array.from({ length: 8 }, (_, i) =>
    i === 0
      ? { endLots: 8n, offset: 2n, slope: 1n }
      : { endLots: 0n, offset: 0n, slope: 0n },
  );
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
    bids: regions,
    asks: regions,
  };
  const config = { programAddress: program };
  const create = maker.getCreateBookInstruction(
    {
      owner,
      book,
      price,
      domain: domain.address,
      market: market.address,
      capital: capital.address,
      id: 2,
      shape,
      updater: updater.address,
      expiry: 1500n,
    },
    config,
  );
  if (profile === "maker-default") {
    await send("default refuses publication", create, [], 6000);
    continue;
  }
  await send("initialize maker book", create);
  const state = maker.getBookDecoder().decode(bytes(book)!);
  assert.equal(state.updater, updater.address);
  assert.equal(state.structuralEpoch, 1n);
  const publish = (actor: Keypair, expectedSequence: bigint, anchor: bigint) =>
    maker.getPublishInstruction(
      { actor, book, price, expectedEpoch: 1n, expectedSequence, anchor },
      config,
    );
  await send("foreign reprice", publish(foreign, 0n, 1000n), [foreign], 6002);
  await send("publish first quote", publish(updater, 0n, 1000n), [updater]);
  const terms = {
    version: 1,
    domain: domain.address,
    market: market.address,
    capital: capital.address,
    id: 2,
    structuralEpoch: 1n,
    side: 0,
    lots: 2n,
    inventory: 0n,
    consumed: 0n,
  };
  const quote = (request = terms) =>
    maker.getQuoteInstruction({ book, price, request }, config);
  assert(quote().accounts.every((a) => a.role === 0));
  const read = async (
    label: string,
    gross: bigint,
    request = terms,
    sealed?: Awaited<ReturnType<typeof sign>>,
  ) => {
    const before = [bytes(book), bytes(price)];
    const meta = await send(label, quote(request), [], undefined, sealed);
    const response = maker
      .getResponseDecoder()
      .decode(meta.returnData().data());
    assert.deepEqual(response.request, request);
    assert.equal(response.gross, gross);
    assert.deepEqual([bytes(book), bytes(price)], before);
  };
  await read("quote two lots", 2005n);
  await read("consumed depth reprices", 2007n, { ...terms, consumed: 1n });
  await send(
    "old publication sequence",
    publish(updater, 0n, 999n),
    [updater],
    6003,
  );
  svm.expireBlockhash();
  const delayed = await sign(quote());
  const update = publish(owner, 1n, 980n);
  await send("owner reprices", update, [], undefined, await sign(update));
  await read("original signed quote after reprice", 1965n, terms, delayed);
  await send(
    "reject wrong capital",
    quote({ ...terms, capital: foreign.address }),
    [],
    6001,
  );
  clock(900n, clockTime + 120n);
  await read("exact local age limits", 1965n);
  clock(901n, clockTime + 120n);
  await send("slot expired", quote(), [], 6003);
  clock(900n, clockTime + 121n);
  await send("time expired", quote(), [], 6003);
  clock(1500n, clockTime + 122n);
  await send("expired updater", publish(updater, 2n, 999n), [updater], 6002);
}
console.log(JSON.stringify(rows, null, 2));
