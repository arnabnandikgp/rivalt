import { blockhash, type Blockhash, type Instruction } from '@solana/kit';
import { ComputeBudgetProgram, Connection, Keypair, TransactionMessage, VersionedTransaction, type PublicKey } from '@solana/web3.js';

export const V1_PACKET_LIMIT = 4_096;
export class CanonicalPacketSizeError extends Error {}
export type CanonicalTransactionBudget = {
  computeUnitLimit: number;
  heapSize?: number;
  loadedAccountsDataSizeLimit: number;
};

/** All submitted instructions use inline accounts and v1 header resource limits. */
export function compileCanonicalTransaction(
  common: { payerKey: PublicKey; recentBlockhash: Blockhash },
  instructions: Instruction[],
  budget: CanonicalTransactionBudget,
) {
  const { computeUnitLimit, loadedAccountsDataSizeLimit, heapSize } = budget;
  if (!Number.isInteger(computeUnitLimit) || computeUnitLimit < 1 || computeUnitLimit > 1_400_000 ||
      !Number.isInteger(loadedAccountsDataSizeLimit) || loadedAccountsDataSizeLimit < 1 ||
      loadedAccountsDataSizeLimit > 64 * 1024 * 1024) {
    throw new Error('Invalid canonical transaction resource budget');
  }
  if (heapSize !== undefined && (!Number.isSafeInteger(heapSize) || heapSize < 32 * 1024 ||
      heapSize > 256 * 1024 || heapSize % 1024 !== 0)) {
    throw new Error('Invalid transaction heap size');
  }
  if (instructions.length === 0) throw new Error('Empty canonical transaction');
  if (instructions.some(ix => ix.programAddress === ComputeBudgetProgram.programId.toBase58())) {
    throw new Error('Pass resource limits through the budget, not compute-budget instructions');
  }
  if (instructions.some(ix => ix.programAddress === 'AddressLookupTab1e1111111111111111111111111')) {
    throw new Error('Rivalt does not manage address lookup tables');
  }
  const message = new TransactionMessage({ ...common, instructions });
  const transaction = new VersionedTransaction(message.compileToV1Message({ ...budget, priorityFeeLamports: 0n }));
  const wireBytes = transaction.serialize().length;
  if (wireBytes > V1_PACKET_LIMIT) {
    throw new CanonicalPacketSizeError(`Canonical transaction is ${wireBytes} bytes; v1 limit is ${V1_PACKET_LIMIT}`);
  }
  return { transaction, wireBytes };
}

/** The blockhash always occupies 32 bytes. Use the real payer for account deduplication. */
export function fitsCanonicalPacket(payerKey: PublicKey, instructions: Instruction[], budget: CanonicalTransactionBudget) {
  try {
    compileCanonicalTransaction({ payerKey, recentBlockhash: blockhash('11111111111111111111111111111111') }, instructions, budget);
    return true;
  } catch (error) {
    if (error instanceof CanonicalPacketSizeError) return false;
    throw error;
  }
}

export async function signCanonicalInstructions(
  connection: Pick<Connection, 'getLatestBlockhash'>,
  payer: Keypair,
  instructions: Instruction[],
  budget: CanonicalTransactionBudget,
  additionalSigners: Keypair[] = [],
) {
  const lifetime = await connection.getLatestBlockhash('confirmed');
  const { transaction, wireBytes } = compileCanonicalTransaction(
    { payerKey: payer.publicKey, recentBlockhash: lifetime.blockhash }, instructions, budget,
  );
  const signers = [...new Map([payer, ...additionalSigners].map(signer => [signer.address, signer])).values()];
  await transaction.sign(signers);
  return { transaction, lifetime, wireBytes };
}
