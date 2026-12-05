// Provision only the local SOL used for fees and rent. Collateral follows the signed SPL path.
import { address, lamports, type Address, type Lamports } from "@solana/kit";
import type { LiteSVM } from "litesvm";

const system = address("11111111111111111111111111111111");

export function fundLocalWallet(svm: LiteSVM, wallet: Address, amount: Lamports) {
  const previous = svm.getAccount(wallet);
  if (previous.exists && (previous.programAddress !== system || previous.executable || previous.data.length !== 0)) {
    throw Error("Expected a local system wallet");
  }
  svm.setAccount({
    address: wallet,
    programAddress: system,
    executable: false,
    lamports: lamports((previous.exists ? previous.lamports : 0n) + amount),
    space: 0n,
    data: new Uint8Array(),
  });
}
