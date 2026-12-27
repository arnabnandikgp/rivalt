import { describe, expect, it } from "vitest";
import {
  blockhash,
  createNoopSigner,
  getAddressDecoder,
  getCompiledTransactionMessageDecoder,
  getTransactionDecoder,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { signCanonicalInstructions } from "./canonical-transport.js";
import { getWithdrawInstruction } from "./generatedUnified/instructions/withdraw.js";
import { getQuoteInstructionDataEncoder } from "./generatedV03Maker/instructions/quote.js";
import { getResponseCodec } from "./generatedV03Maker/types/response.js";
import { withWithdrawalAccounts } from "./v03-execution.js";

// Synthetic distinct addresses give a reproducible wire envelope. No account
// initialization, program execution or evidence of actual compute use here.
const key = (n: number) => getAddressDecoder().decode(new Uint8Array(32).fill(n));
const connection = {
  getLatestBlockhash: async () => ({
    blockhash: blockhash("11111111111111111111111111111111"),
    lastValidBlockHeight: 100n,
  }),
};
const budget = {
  computeUnitLimit: 1_400_000,
  heapSize: 256 * 1024,
  loadedAccountsDataSizeLimit: 32 * 1024 * 1024,
};

describe("Rivalt Lean pilot wire baselines", () => {
  it("fits a single v1 withdrawal at full cross capacity with either payer", async () => {
    const owner = await Keypair.fromSeed(new Uint8Array(32).fill(100));
    const separate = await Keypair.fromSeed(new Uint8Array(32).fill(101));
    const base = getWithdrawInstruction({
      owner: createNoopSigner(owner.address),
      domain: key(1), margin: key(2), ledger: key(3), mint: key(4),
      vaultAuthority: key(5), vault: key(6), wallet: key(7), amount: 1n,
    });
    const rows = Array.from({ length: 17 }, (_, i) => ({
      id: i + 1, state: key(10 + 3 * i), risk: key(11 + 3 * i), settlement: key(12 + 3 * i),
    }));
    expect(() => withWithdrawalAccounts(base, rows)).toThrow("Invalid portfolio market order");
    for (const count of [0, 1, 4, 8, 16]) {
      for (const collect of count ? [false, true] : [false]) {
        const markets = rows.slice(0, count).map(({ id, state, risk, settlement }) =>
          collect ? { id, state, risk, settlement } : { id, state, risk });
        const ix = withWithdrawalAccounts(base, markets);
        for (const payer of [owner, separate]) {
          const other = payer !== owner;
          const { transaction, wireBytes } = await signCanonicalInstructions(
            connection, payer, [ix], budget, other ? [owner] : [],
          );
          const wire = transaction.serialize();
          const message = getCompiledTransactionMessageDecoder().decode(
            getTransactionDecoder().decode(wire).messageBytes,
          );
          expect(message.version).toBe(1);
          expect(transaction.signatures).toHaveLength(other ? 2 : 1);
          for (const signature of transaction.signatures) expect(signature.some(b => b !== 0)).toBe(true);
          // Nine base accounts and clearing, then two witnesses per market
          // and a settlement shard for each collection.
          const keys = message.staticAccounts.length;
          expect(keys).toBe(10 + count * (collect ? 3 : 2) + Number(other));
          expect(keys).toBeLessThanOrEqual(64);
          expect(wire.length).toBe(wireBytes);
          expect(wireBytes).toBeLessThanOrEqual(4096);
          if (count === 16 && collect) expect(wireBytes).toBe(other ? 2155 : 2059);
        }
      }
    }
  });

  it("encodes the full request in both the maker call and its response", () => {
    const request = {
      version: 1, domain: key(1), market: key(2), capital: key(3), id: 1,
      structuralEpoch: 2n, side: 0, lots: 2n, inventory: -3n, consumed: 4n,
    };
    const response = { request, sequence: 33n, gross: 5000n, remaining: 2n, anchor: 2500n };
    const call = getQuoteInstructionDataEncoder().encode({ request });
    const result = getResponseCodec().encode(response);
    expect(call).toHaveLength(142);
    expect(result).toHaveLength(166);
    expect(getResponseCodec().decode(result)).toEqual(response);
    expect(call.slice(8)).toEqual(result.slice(0, 134));
  });
});
