import {
  getAddressEncoder,
  getProgramDerivedAddress,
  getU16Encoder,
  getU32Encoder,
  getBase58Decoder,
  type Address,
  type Instruction,
  type ReadonlyUint8Array,
} from "@solana/kit";
import {
  AddressLookupTableAccount,
  Connection,
  Keypair,
  PublicKey,
} from "@solana/web3.js";
import {
  fromBase64,
  signCanonicalInstructions,
  toBase64,
  UserRpc,
  RIVALT_V03_CLEARING_PROGRAM_ADDRESS as clearing,
  type V03NomineeAccounts,
} from "@rivalt/sdk";
import {
  findAssociatedTokenPda,
  TOKEN_PROGRAM_ADDRESS,
} from "@solana-program/token";

export const rpcUrl = "http://127.0.0.1:18121";
export const uiOrigin = "http://127.0.0.1:18083";
export const key = (value: Address) => getAddressEncoder().encode(value);
export const u32 = (value: number) => getU32Encoder().encode(value);
export const shard = getU16Encoder().encode(0);
export async function pda(
  programAddress: Address,
  ...seeds: (string | ReadonlyUint8Array)[]
) {
  return (await getProgramDerivedAddress({ programAddress, seeds }))[0];
}
export const account = (...seeds: (string | ReadonlyUint8Array)[]) =>
  pda(clearing, ...seeds);
export const walletAccount = async (owner: Address, mint: Address) =>
  (
    await findAssociatedTokenPda({
      owner,
      mint,
      tokenProgram: TOKEN_PROGRAM_ADDRESS,
    })
  )[0];

export type Market = Awaited<ReturnType<typeof marketAccounts>> & {
  id: number;
  symbol: string;
  anchor: string;
  nominees: V03NomineeAccounts[];
};
export type Venue = {
  genesis: string;
  program: Address;
  domain: Address;
  signing: Address;
  mint: Address;
  ledger: Address;
  vault: Address;
  vaultAuthority: Address;
  markets: Market[];
  table: Address;
};
export async function marketAccounts(id: number) {
  const mid = u32(id);
  const [market, marketState, risk, layout, budget, fees, settlement] =
    await Promise.all([
      account("market", mid),
      account("mstate", mid),
      account("risk_snap", shard, mid),
      account("risk_layout", mid),
      account("exposure_cap", mid, shard),
      account("fee", mid, shard),
      account("settle", mid, shard),
    ]);
  return { market, marketState, risk, layout, budget, fees, settlement };
}
export async function traderAccounts(owner: Address, market: number) {
  const margin = await account("margin", key(owner), u32(market));
  const position = await account("iso", key(margin), u32(market), shard);
  const record = await account("exec", key(position));
  return { margin, position, record };
}

export type SignedOriginal = { signature: string; wire: string };
export class SubmissionRefused extends Error {}
export class LocalChain {
  readonly rpc = new UserRpc(rpcUrl);
  readonly connection = new Connection(rpcUrl, "confirmed");

  async bytes(address: Address, program?: Address) {
    const { value } = await this.rpc.call("getAccountInfo", [
      address,
      { encoding: "base64", commitment: "confirmed" },
    ]);
    if (!value) return null;
    if (program && (value.owner !== program || value.executable))
      throw Error("Unexpected account owner");
    return fromBase64(value.data[0]);
  }
  async read(address: Address, program: Address = clearing) {
    const value = await this.bytes(address, program);
    if (!value) throw Error("Missing account " + address);
    return value;
  }
  async lookup(address: Address) {
    const bytes = await this.read(
      address,
      "AddressLookupTab1e1111111111111111111111111" as Address,
    );
    return new AddressLookupTableAccount({
      key: new PublicKey(address),
      state: AddressLookupTableAccount.deserialize(bytes),
    });
  }
  async send(
    payer: Keypair,
    instructions: Instruction[],
    signers: Keypair[] = [],
    tables?: AddressLookupTableAccount[],
    onSigned?: (signature: string, original: SignedOriginal) => void,
  ) {
    const { transaction } = await signCanonicalInstructions(
      this.connection,
      payer,
      instructions,
      {
        computeUnitLimit: 1_400_000,
        loadedAccountsDataSizeLimit: 32 * 1024 * 1024,
        heapSize: 256 * 1024,
      },
      signers,
      tables,
    );
    const signature = getBase58Decoder().decode(transaction.signatures[0]);
    const original = { signature, wire: toBase64(transaction.serialize()) };
    onSigned?.(signature, original);
    return this.confirmOriginal(original, true);
  }
  async confirmOriginal(
    { signature, wire }: SignedOriginal,
    firstSubmission = false,
  ) {
    // A retry uses the exact wallet signature. Preflight on a retry may fail because
    // the original has already landed and consumed its sequence or reservation.
    try {
      const returned = await this.rpc.call("sendTransaction", [
        wire,
        { encoding: "base64", preflightCommitment: "confirmed", maxRetries: 3 },
      ]);
      if (returned !== signature)
        throw Error("RPC returned a different transaction signature");
    } catch (error) {
      if (
        firstSubmission &&
        error instanceof Error &&
        error.message.startsWith(
          "RPC sendTransaction rejected: Program rejected instruction",
        )
      )
        throw new SubmissionRefused(error.message);
    }
    for (let i = 0; i < 150; i++) {
      const { value } = await this.rpc.call("getSignatureStatuses", [
        [signature],
        { searchTransactionHistory: true },
      ]);
      if (value[0]?.err)
        throw new SubmissionRefused(
          "Transaction refused " + JSON.stringify(value[0].err),
        );
      if (["confirmed", "finalized"].includes(value[0]?.confirmationStatus))
        return signature;
      await new Promise((resolve) => setTimeout(resolve, 200));
    }
    throw Error("Confirmation pending for " + signature);
  }
}
