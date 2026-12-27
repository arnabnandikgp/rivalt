/** Signed local comparison for C08. The caller supplies the very ELF checked by the compiler. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import {
  getAddressDecoder,
  getCompiledTransactionMessageDecoder,
  getTransactionDecoder,
  getU64Encoder,
  lamports,
  type Address,
  type Instruction,
  type ReadonlyUint8Array,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import {
  getMintEncoder,
  getTokenEncoder,
  TOKEN_PROGRAM_ADDRESS as token,
} from "@solana-program/token";
import { FailedTransactionMetadata, LiteSVM } from "litesvm";
import { signCanonicalInstructions } from "@rivalt/sdk";
import { fundLocalWallet } from "./local-sol.js";

const key = (n: number) =>
  getAddressDecoder().decode(new Uint8Array(32).fill(n));
const program = key(101),
  mint = key(15),
  wallet = key(16),
  vault = key(17),
  vaultAuthority = key(18);
const payer = await Keypair.fromSeed(new Uint8Array(32).fill(101));
const owner = await Keypair.fromSeed(new Uint8Array(32).fill(100));
const wide = (n: bigint) => getU64Encoder().encode(n);
const budget = {
  computeUnitLimit: 1_400_000,
  heapSize: 256 * 1024,
  loadedAccountsDataSizeLimit: 32 * 1024 * 1024,
};
function bank(code: Buffer) {
  const svm = new LiteSVM().withSigverify(true).withBlockhashCheck(true);
  svm.addProgram(program, code);
  fundLocalWallet(svm, payer.address, lamports(1_000_000_000n));
  fundLocalWallet(svm, owner.address, lamports(1_000_000_000n));
  return svm;
}
function put(
  svm: LiteSVM,
  address: Address,
  data: ReadonlyUint8Array,
  programAddress: Address = program,
) {
  const space = BigInt(data.length);
  svm.setAccount({
    address,
    data: Buffer.from(data),
    programAddress,
    executable: false,
    space,
    lamports: lamports(svm.minimumBalanceForRentExemption(space)),
  });
}
async function sign(svm: LiteSVM, ix: Instruction, withOwner: boolean) {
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
    [ix],
    budget,
    withOwner ? [owner] : [],
  );
  const wire = signed.transaction.serialize();
  const tx = getTransactionDecoder().decode(wire);
  const keys = getCompiledTransactionMessageDecoder().decode(
    tx.messageBytes,
  ).staticAccounts;
  assert(
    signed.transaction.version === 1 &&
      wire.length <= 4096 &&
      keys.length <= 64,
  );
  return { wire, keys };
}

const [path, expectedHash, ...extra] = process.argv.slice(2);
assert(
  path && expectedHash && extra.length === 0,
  "Pass the ELF and its reviewed SHA-256",
);
const elf = readFileSync(path);
const digest = createHash("sha256").update(elf).digest("hex");
assert.equal(digest, expectedHash);
console.log("CheckedDeposit", elf.length, digest);

// LiteSVM 1.6.1 distinguishes fieldless instruction errors and SPL custom codes.
const data = 2,
  account = 3,
  programId = 6,
  privilege = 37;
const insufficient = { custom: 1 },
  decimals = { custom: 18 },
  authority = { custom: 4 };
const scenarios = [
  ["one", 1n, null, 1],
  ["part", 13n, null, 1],
  ["all", 20n, null, 1],
  ["insufficient", 21n, insufficient, 1],
  ["max", (1n << 64n) - 1n, insufficient, 1],
  ["zero", 0n, data, 0],
  ["decimals", 1n, decimals, 1],
  ["otherOwner", 1n, authority, 1],
  ["missingSigner", 1n, privilege, 0],
  ["duplicate", 1n, account, 0],
  ["short", 1n, data, 0],
  ["long", 1n, data, 0],
  ["extra", 1n, account, 0],
  ["program", 1n, programId, 0],
  ["readonly", 1n, privilege, 0],
] as const;
for (const [name, amount, expectedError, callCount] of scenarios) {
  const svm = bank(elf);
  put(
    svm,
    mint,
    getMintEncoder().encode({
      mintAuthority: null,
      supply: 280n,
      decimals: name === "decimals" ? 5 : 6,
      isInitialized: true,
      freezeAuthority: null,
    }),
    token,
  );
  const tok = (who: Address, value: bigint) =>
    Uint8Array.from(
      getTokenEncoder().encode({
        mint,
        owner: who,
        amount: value,
        delegate: null,
        state: 1,
        isNative: null,
        delegatedAmount: 0n,
        closeAuthority: null,
      }),
    );
  put(
    svm,
    wallet,
    tok(name === "otherOwner" ? payer.address : owner.address, 20n),
    token,
  );
  put(svm, vault, tok(vaultAuthority, 260n), token);
  const signed = name !== "missingSigner";
  const accounts: NonNullable<Instruction["accounts"]>[number][] = [
    { address: wallet, role: 1 },
    { address: mint, role: 0 },
    {
      address: name === "duplicate" ? wallet : vault,
      role: name === "readonly" ? 0 : 1,
    },
    { address: owner.address, role: signed ? 2 : 0 },
    { address: name === "program" ? program : token, role: 0 },
  ];
  if (name === "extra") accounts.push({ address: key(71), role: 0 });
  const tx = await sign(
    svm,
    {
      programAddress: program,
      accounts,
      data:
        name === "long"
          ? Uint8Array.of(...wide(amount), 0)
          : wide(amount).slice(0, name === "short" ? 7 : 8),
    },
    signed,
  );
  const all = [wallet, mint, vault, owner.address, token, program];
  const before = all.map((a) => svm.getAccount(a));
  const result = svm.sendTransaction(getTransactionDecoder().decode(tx.wire));
  const failed = result instanceof FailedTransactionMetadata;
  const receipt = failed ? result.meta() : result;
  const inner = receipt.innerInstructions().flat();
  const success = expectedError === null;
  if (result instanceof FailedTransactionMetadata) {
    const failure = result.err();
    assert(typeof failure === "object" && "err" in failure, name);
    const tag = failure.err();
    if (typeof tag === "number") assert.equal(tag, expectedError, name);
    else {
      assert("code" in tag, name);
      assert.deepEqual({ custom: tag.code }, expectedError, name);
    }
  }
  assert(
    receipt.computeUnitsConsumed() > 0n &&
      receipt.computeUnitsConsumed() <= BigInt(budget.computeUnitLimit),
  );
  console.log(
    name,
    tx.wire.length,
    Number(receipt.computeUnitsConsumed()),
    inner.length,
    failed ? "refusal" : "ok",
  );
  assert.equal(failed, !success, receipt.logs().join("\n"));
  const changed = success ? amount : 0n;
  const expected = before.map((v, i) =>
    !success || !(i === 0 || i === 2)
      ? v
      : {
          ...v,
          data:
            i === 0
              ? tok(owner.address, 20n - changed)
              : tok(vaultAuthority, 260n + changed),
        },
  );
  assert.deepEqual(
    all.map((a) => svm.getAccount(a)),
    expected,
  );
  assert.equal(inner.length, callCount, name);
  if (inner.length) {
    assert.equal(inner.length, 1);
    const ix = inner[0].instruction();
    assert.equal(tx.keys[ix.programIdIndex()], token);
    assert.deepEqual(
      [...ix.accounts()].map((i) => tx.keys[i]),
      [wallet, mint, vault, owner.address],
    );
    assert.deepEqual([...ix.data()], [12, ...wide(amount), 6]);
  }
}
