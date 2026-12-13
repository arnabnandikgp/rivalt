import { AccountRole, type Address, type Instruction } from "@solana/kit";
import {
  getExecuteBestInstruction,
  getExecuteRouteInstruction,
  type ExecuteBestInput,
  getSettleProfitInstruction,
  getWithdrawInstruction,
  getReleasePositionCashInstruction,
  type SettleProfitInput,
  type WithdrawInput,
} from "./generatedV03/index.js";
import { riskPageAddress, type RiskPage } from "./v03-preparation.js";
import {
  getExecuteRestingOrderInstruction, getPlaceRestingOrderInstruction, getCancelRestingOrderInstruction,
  type ExecuteRestingOrderInput, type PlaceRestingOrderInput, type CancelRestingOrderInput,
} from "./generatedV03Orders/index.js";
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
  firmPublication?: Address;
};

export type V03RouteCoverage = {
    nominees: ReadonlyArray<V03NomineeAccounts>;
    traderPosition?: Address;
    otherMarkets?: ReadonlyArray<{ state: Address; risk: Address }>;
    pages: ReadonlyArray<RiskPage>;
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
  extension: V03RouteCoverage,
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
  return withRouteCoverage(base, extension);
}

export async function withRouteCoverage(base: Instruction, extension: V03RouteCoverage, order?: Address, readonlyWitnesses: readonly Address[] = []): Promise<Instruction> {
  const accounts = new Map<Address, AccountRole>();
  const add = (key: Address, write = false) => {
    const role = write ? AccountRole.WRITABLE : AccountRole.READONLY;
    const old = accounts.get(key);
    if (old !== undefined && old !== role)
      throw new RangeError("Conflicting account privileges");
    accounts.set(key, role);
  };
  for (const witness of readonlyWitnesses) add(witness);
  if (order) add(order, true);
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
    if (c.firmPublication) add(c.firmPublication);
  }
  for (const m of extension.otherMarkets ?? []) {
    add(m.state);
    add(m.risk);
  }
  for (const page of await Promise.all(extension.pages.map(riskPageAddress)))
    add(page, true);
  if (accounts.size > 64)
    throw new RangeError("Clearing accepts at most 64 remaining accounts. Narrow page coverage or rebuild an explicit route.");
  if (base.accounts!.some((m) => accounts.has(m.address)))
    throw new RangeError("Duplicate fixed account");
  return {
    ...base,
    accounts: [
      ...base.accounts!,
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

export type ProfitPaymentAccounts = {
  settlement: Address;
  otherMarkets?: ReadonlyArray<{ state: Address; risk: Address }>;
  position?: Address;
  pages?: ReadonlyArray<Address>;
};

/** Supply the target's canonical funded pool and the current inputs for all other cross slots. */
export function buildV03ProfitPayment(
  input: SettleProfitInput,
  accounts: ProfitPaymentAccounts,
): Instruction {
  const ix = getSettleProfitInstruction(input);
  const extra = [
    ...[
      accounts.settlement,
      ...(accounts.position ? [accounts.position] : []),
      ...new Set(accounts.pages ?? []),
    ].map((address) => ({ address, role: AccountRole.WRITABLE })),
    ...(accounts.otherMarkets ?? []).flatMap((m) =>
      [m.state, m.risk].map((address) => ({
        address,
        role: AccountRole.READONLY,
      })),
    ),
  ];
  const fixed = new Set(ix.accounts.map((x) => x.address));
  if (
    extra.some((x) => fixed.has(x.address)) ||
    new Set(extra.map((x) => x.address)).size !== extra.length
  )
    throw new RangeError("Duplicate profit payment account");
  return { ...ix, accounts: [...ix.accounts, ...extra] };
}

type WithdrawalMarket = Parameters<typeof withWithdrawalAccounts>[1][number];

/** Sign and submit the returned instructions in one transaction. The owner authorizes both
 * payment and the exact token withdrawal. Use the post-payment portfolio for debt and page coverage. */
export function buildV03SettleAndWithdraw(
  payment: Omit<SettleProfitInput, "signer">,
  coverage: ProfitPaymentAccounts,
  withdrawal: Pick<
    WithdrawInput,
    "owner" | "mint" | "vaultAuthority" | "vault" | "wallet" | "amount"
  >,
  postPaymentMarkets: WithdrawalMarket[],
  release?: { amount: bigint; pages: Address[] },
): Instruction[] {
  const { owner } = withdrawal;
  const { domain, margin, ledger } = payment;
  const instructions = [
    buildV03ProfitPayment({ ...payment, signer: owner }, coverage),
  ];
  if (release) {
    if (
      !coverage.position ||
      release.amount <= 0n ||
      release.amount > BigInt(withdrawal.amount) ||
      postPaymentMarkets.length !== 1
    )
      throw new RangeError("Invalid isolated cash release");
    instructions.push(
      withWithdrawalAccounts(
        getReleasePositionCashInstruction({
          owner,
          domain,
          margin,
          ledger,
          position: coverage.position,
          layout: payment.layout,
          record: payment.record,
          amount: release.amount,
        }),
        postPaymentMarkets,
        release.pages,
      ),
    );
  }
  const external = getWithdrawInstruction({
    domain,
    margin,
    ledger,
    ...withdrawal,
  });
  instructions.push(
    withWithdrawalAccounts(
      external,
      coverage.position ? [] : postPaymentMarkets,
    ),
  );
  return instructions;
}

export function buildV03RestingExecution(input: ExecuteRestingOrderInput, order: Address, coverage: V03RouteCoverage) {
  return withRouteCoverage(getExecuteRestingOrderInstruction(input), coverage, order);
}
type OrderCoverage = Omit<V03RouteCoverage, "nominees">;
export function buildV03RestingPlacement(input: PlaceRestingOrderInput, coverage: OrderCoverage) {
  return withRouteCoverage(getPlaceRestingOrderInstruction(input), { ...coverage, nominees: [] });
}
export function buildV03RestingCancellation(input: CancelRestingOrderInput, coverage: OrderCoverage) {
  return withRouteCoverage(getCancelRestingOrderInstruction(input), { ...coverage, nominees: [] });
}
