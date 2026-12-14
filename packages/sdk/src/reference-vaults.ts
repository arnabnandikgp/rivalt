// Client for the two external example programs. Their deployment addresses belong to the caller.
import {
  AccountRole,
  address,
  type Address,
  type AccountMeta,
  type Instruction,
  getU64Encoder,
} from "@solana/kit";
import { RIVALT_V03_CLEARING_PROGRAM_ADDRESS as clearing } from "./generatedUnified/index.js";

const instructions = address("Sysvar1nstructions1111111111111111111111111");
const read = (address: Address): AccountMeta => ({
  address,
  role: AccountRole.READONLY,
});
const write = (address: Address): AccountMeta => ({
  address,
  role: AccountRole.WRITABLE,
});
const signer = (address: Address): AccountMeta => ({
  address,
  role: AccountRole.READONLY_SIGNER,
});

export type ReferenceVault = {
  program: Address;
  config: Address;
  owner: Address;
};

/** The signed middle instruction must anticipate the grant's single root-sequence increment. */
export function managedOrderBundle(
  vault: ReferenceVault,
  actor: Address,
  sequence: bigint,
  financial: {
    margin: Address;
    position: Address;
    risk: Address;
    marketState: Address;
  },
  order: Instruction,
): [Instruction, Instruction, Instruction] {
  if (sequence < 0n || sequence >= (1n << 64n) - 1n)
    throw RangeError("Invalid vault sequence");
  if (
    order.programAddress !== clearing ||
    order.accounts?.[0]?.address !== actor ||
    order.accounts?.[9]?.address !== financial.margin
  )
    throw Error("Managed order signer or margin mismatch");
  const common = [signer(actor), write(vault.config), read(vault.owner)];
  const action = (
    seq: bigint,
    tag: number,
    accounts: AccountMeta[],
  ): Instruction => ({
    programAddress: vault.program,
    accounts: [...common, ...accounts],
    data: Uint8Array.from([...getU64Encoder().encode(seq), tag]),
  });
  return [
    action(sequence, 4, [
      write(financial.margin),
      read(financial.position),
      read(financial.risk),
      read(financial.marketState),
      read(instructions),
      read(clearing),
    ]),
    order,
    action(sequence + 1n, 5, [write(financial.margin), read(clearing)]),
  ];
}

/** Permissionless crank. Only the canonical price account is writable. */
export function publishPassiveAnchor(
  vault: ReferenceVault,
  actor: Address,
  market: { risk: Address; marketState: Address },
  quote: { book: Address; price: Address; updater: Address; producer: Address },
): Instruction {
  return {
    programAddress: vault.program,
    accounts: [
      signer(actor),
      read(vault.config),
      read(vault.owner),
      read(market.risk),
      read(market.marketState),
      read(quote.book),
      write(quote.price),
      read(quote.updater),
      read(quote.producer),
    ],
    data: Uint8Array.of(0, 0, 0, 0, 0, 0, 0, 0, 16),
  };
}
