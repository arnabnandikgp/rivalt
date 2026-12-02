import assert from "node:assert/strict";
import {
  address,
  lamports,
  getTransactionDecoder,
  type Instruction,
  type Address,
} from "@solana/kit";
import type { Keypair, AddressLookupTableAccount } from "@solana/web3.js";
import { LiteSVM } from "litesvm";
import { signCanonicalInstructions } from "@rivalt/sdk";
import * as c from "@rivalt/sdk/v03";
import * as m from "@rivalt/sdk/v03-maker";
import * as o from "@rivalt/sdk/v03-test-oracle";

/** Use the actual finalized RPC bytes and the binaries dumped from that bank. */
export function forkFundingBank(
  bank: {
    keys: string[];
    accounts: {
      owner: string;
      data: [string, string];
      lamports: number;
      executable: boolean;
    }[];
  },
  clearingElf = process.env.RIVALT_V03_ELF!,
) {
  const svm = new LiteSVM()
    .withTransactionHistory(256n)
    .withSigverify(true)
    .withBlockhashCheck(true);
  const clearing = c.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
    testOracle = o.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS,
    producer = m.RIVALT_V03_MAKER_PROGRAM_ADDRESS;
  svm.addProgramFromFile(clearing, clearingElf);
  svm.addProgramFromFile(testOracle, process.env.RIVALT_V03_ORACLE_ELF!);
  svm.addProgramFromFile(producer, process.env.RIVALT_MAKER_A_ELF!);
  const secondary = address("HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe");
  if (bank.keys.includes(secondary))
    svm.addProgramFromFile(secondary, process.env.RIVALT_MAKER_B_ELF!);
  for (const [i, key] of bank.keys.entries()) {
    const raw = bank.accounts[i],
      data = Buffer.from(raw.data[0], "base64");
    svm.setAccount({
      address: address(key),
      programAddress: address(raw.owner),
      executable: raw.executable,
      lamports: lamports(BigInt(raw.lamports)),
      space: BigInt(data.length),
      data,
    });
  }

  return svm;
}

export async function signBankTransaction(
  svm: LiteSVM,
  payer: Keypair,
  ix: Instruction[],
  signers: Keypair[],
  tables: AddressLookupTableAccount[] = [],
) {
  svm.expireBlockhash();
  const signed = await signCanonicalInstructions(
    {
      async getLatestBlockhash() {
        return {
          blockhash: svm.latestBlockhash(),
          lastValidBlockHeight: 1_000_000n,
        };
      },
    },
    payer,
    ix,
    {
      computeUnitLimit: 1_400_000,
      heapSize: 256 * 1024,
      loadedAccountsDataSizeLimit: 8 * 1024 * 1024,
    },
    signers,
    tables,
  );
  const wire = signed.transaction.serialize();
  return { signed, wire, tx: getTransactionDecoder().decode(wire) };
}

export function fundingBankRpc(svm: LiteSVM) {
  return {
    async call(method: string, params: unknown[] = []) {
      assert.equal(method, "getMultipleAccounts");
      const keys = params[0] as Address[];
      return {
        context: { slot: Number(svm.getClock().slot) },
        value: keys.map((key) => {
          const a = svm.getAccount(key);
          return a.exists
            ? {
                owner: a.programAddress,
                executable: a.executable,
                data: [Buffer.from(a.data).toString("base64"), "base64"],
              }
            : null;
        }),
      };
    },
  };
}
