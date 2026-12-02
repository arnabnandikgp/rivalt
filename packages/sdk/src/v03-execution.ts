import { AccountRole, type Address, type Instruction } from "@solana/kit";
import {
  getExecuteBestInstruction,
  getExecuteRouteInstruction,
  type ExecuteBestInput,
} from "./generatedV03/index.js";
import { riskPageAddress, type RiskPage } from "./v03-preparation.js";
import { selectMakerIds } from "./maker-shortlist.js";

export type V03NomineeAccounts = {
  id: number;
  registration: Address;
  lane: Address;
  position: Address;
  record: Address;
  producer: Address;
  programData: Address;
  book: Address;
  price: Address;
};

/** Use depth and price only to shortlist. The wallet signs the IDs and clearing selects the actual allocation. */
export function shortlistV03(
  candidates: ReadonlyArray<{ id: number; quantity: bigint; gross: bigint }>,
  buy: boolean,
  quantity: bigint,
): number[] {
  if (
    quantity <= 0n ||
    new Set(candidates.map((c) => c.id)).size !== candidates.length ||
    candidates.some(
      (c) =>
        !Number.isInteger(c.id) ||
        c.id < 0 ||
        c.id > 0xffff_ffff ||
        c.quantity < 0n ||
        c.gross < 0n,
    )
  )
    throw new RangeError("Invalid candidate depth");
  return [
    ...selectMakerIds(
      candidates.filter((c) => c.quantity > 0n && c.gross > 0n),
      buy ? 0 : 1,
      quantity,
      2,
      3,
      [],
    ),
  ].sort((a, b) => a - b);
}

export async function buildV03MarketOrder(
  kind: "best" | "explicit",
  input: ExecuteBestInput,
  extension: {
    nominees: ReadonlyArray<V03NomineeAccounts>;
    traderPosition?: Address;
    otherMarkets?: ReadonlyArray<{ state: Address; risk: Address }>;
    pages: ReadonlyArray<RiskPage>;
  },
): Promise<Instruction> {
  const candidates = input.intent.candidates;
  if (
    candidates.length < 1 ||
    candidates.length > 3 ||
    extension.nominees.length !== candidates.length ||
    candidates.some(
      (c, i) =>
        c.id !== extension.nominees[i].id ||
        (i > 0 && candidates[i - 1].id >= c.id),
    )
  )
    throw new RangeError("Invalid signed candidate set");
  const exact = candidates.map((c) => BigInt(c.exactLots));
  const legs = exact.filter((q) => q > 0n).length;
  if (
    kind === "best"
      ? legs !== 0
      : legs < 1 ||
        legs > 2 ||
        exact.reduce((a, b) => a + b, 0n) !== BigInt(input.intent.quantity)
  )
    throw new RangeError("Invalid signed allocation");
  const base =
    kind === "best"
      ? getExecuteBestInstruction(input)
      : getExecuteRouteInstruction(input);
  const accounts = new Map<Address, AccountRole>();
  const add = (key: Address, write = false) => {
    const role = write ? AccountRole.WRITABLE : AccountRole.READONLY;
    const old = accounts.get(key);
    if (old !== undefined && old !== role)
      throw new RangeError("Conflicting account privileges");
    accounts.set(key, role);
  };
  if (extension.traderPosition) add(extension.traderPosition, true);
  for (const c of extension.nominees) {
    add(c.registration);
    add(c.lane, true);
    add(c.position, true);
    add(c.record, true);
    add(c.producer);
    add(c.programData);
    add(c.book);
    add(c.price);
  }
  for (const m of extension.otherMarkets ?? []) {
    add(m.state);
    add(m.risk);
  }
  for (const page of await Promise.all(extension.pages.map(riskPageAddress)))
    add(page, true);
  if (base.accounts.some((m) => accounts.has(m.address)))
    throw new RangeError("Duplicate fixed account");
  return {
    ...base,
    accounts: [
      ...base.accounts,
      ...Array.from(accounts, ([address, role]) => ({ address, role })),
    ],
  };
}

/** Supply every occupied market and each pool receiving a realized debt.
 * Isolated cash release also requires its authoritative old/new risk pages. */
export function withWithdrawalAccounts(
  instruction: Instruction,
  markets: {
    id: number;
    state: Address;
    risk: Address;
    settlement?: Address;
  }[],
  pages: Address[] = [],
): Instruction {
  if (
    markets.length > 16 ||
    markets.some(
      (m, i) =>
        !Number.isSafeInteger(m.id) ||
        m.id < 0 ||
        (i > 0 && markets[i - 1].id >= m.id),
    )
  )
    throw new RangeError("Invalid portfolio market order");
  const extra = markets.flatMap((m) => [
    { address: m.state, role: AccountRole.READONLY },
    { address: m.risk, role: AccountRole.READONLY },
    ...(m.settlement
      ? [{ address: m.settlement, role: AccountRole.WRITABLE }]
      : []),
  ]);
  for (const address of new Set(pages))
    extra.push({ address, role: AccountRole.WRITABLE });
  if (new Set(extra.map((m) => m.address)).size !== extra.length)
    throw new RangeError("Duplicate withdrawal account");
  return {
    ...instruction,
    accounts: [...(instruction.accounts ?? []), ...extra],
  };
}
