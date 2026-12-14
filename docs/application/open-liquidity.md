# Building external capital controllers

A Solana program can own an ordinary Rivalt margin root. Derive an authority PDA under the application's program ID, give it a collateral token account and have the application sign capital instructions with `invoke_signed`. The root records the PDA as owner. A separately authorized wallet signs orders. Rivalt decides which trades clear, what collateral can move and when a claim can be paid. The application decides whose capital the PDA holds.

This contract targets the opt-in unified profile with account schema 7, signing domain 7 and V1 transactions with inline accounts. A new application has its own program ID, schema and upgrade authority. Its deployment introduces no clearing account or signing migration. The default release profile refuses financial writes. [Unified contract](../unified-execution.md) · [Native qualification](../verification/open-liquidity.md)

## Choose the financial account

| Application | Financial commitment | Execution | Returning capital |
| --- | --- | --- | --- |
| Passive liquidity vault | Venue-approved maker registration and separately funded isolated maker lane | Traders nominate the ordinary lane. Clearing reads the price and commits the maker's exposure, fees and risk membership | Owner can adjust eligible whole cash while active, unwind against willing makers and release flat principal while a positive unpaid claim remains |
| Managed trading vault | Trader root with an isolated position or an ordinary cross portfolio | The owner's delegate signs ordinary market orders. The fixed-term example uses one isolated market | Clearing collects due debt and checks admission on release. The application withdraws to its treasury before allocating cash to beneficiaries |

Maker governance approval applies to the commitment. Depositors receive rights under the external program. They have no signature privilege on the Rivalt root. Neither vault receives special priority, funding terms or a right to force a counterparty to trade. [Maker recovery instructions](../design/03-instructions-and-transactions.md#ordinary-maker-recovery-and-live-capital)

## Sign and submit

1. Bind the expected clearing program, collateral domain, market, treasury, margin root and financial account at initialization. Verify the token program, mint, treasury authority and account state. Derive `margin(owner, rootId)`, `iso(margin, marketId, subId)` and `exec(financial)` with the generated address encodings. For cross margin the financial record uses the root. Fund rent in the payer named by each instruction.
2. Construct schema-7 creation, SPL deposit and allocation instructions with `@rivalt/sdk/unified`. Forward their exact metas through an allowlisted application operation. Authenticate the caller and verify all destinations *inside the application*. Give the owner PDA signer privilege only in the inner invocation. Preserve every independent outer signer, including venue governance where required.
3. The owner sets one expiring delegate per margin root. Flag 1 authorizes trader orders, including the venue's supported resting-order lifecycle. Flag 4 requests ordinary payment into that financial account. Flag 8 authorizes only maker inventory unwind. Replacing or clearing a grant advances the margin sequence. Deposits, withdrawals, changes to active maker capital and setting delegation retain their owner authorization. The grant belongs to the root and may cover more positions than a controller's mandate, so a controller with narrower terms must enforce them.
4. Load current signing domain, margin sequence, execution record, nonce, position and maker generations, quotes and risk accounts. Call `buildUnifiedMarketOrder` and submit the signed clearing instruction at the top level. Explicit binds the allocation, Strict Best binds a bounded candidate set and BestOfMenu binds separately authorized vectors. A stale nonce, missing winning destination, expired quote or failed admission causes rollback.
5. Follow finalized signatures on the original genesis. Indexer fill projections identify the ordinary financial account and the actual top-level instruction index, including when it sits between grant and revoke. Index external investment rights separately using the external program ID, configuration and sequence. Use authenticated on-chain state to authorize cash movement.

The generated inner instruction can use a no-op signer to describe the PDA's required privilege. A no-op signer cannot produce a transaction signature. For example, a trader controller can wrap the following grant in its authorized CPI entry point.

```ts
import { createNoopSigner } from "@solana/kit";
import { controllerTraderAddresses, controllerDelegation, controllerCpiAccounts } from "@rivalt/sdk";

const { margin, position, isolatedRecord } =
  await controllerTraderAddresses(ownerPda, rootId, marketId);
const grant = controllerDelegation({ owner: createNoopSigner(ownerPda), margin }, {
  account: "trader", delegate: managerAddress, expiry: expiryUnixSeconds, trading: true,
});
const outerMetas = controllerCpiAccounts(ownerPda, grant);
// Encode grant.data in the controller's allowlisted instruction and append outerMetas.
// That controller verifies the grant and signs the CPI with its own authority seeds.
```

The SDK also exposes `controllerDelegation(input, null)` for revocation. `@rivalt/maker-kit` exports the active-capital and flat-release builders, publication interfaces and a reference inventory-sensitive curve. `@rivalt/sdk/reference-vaults` contains the example-specific `publishPassiveAnchor` and `managedOrderBundle` builders. Independent programs can use their own instruction ABI. [Typed controller helpers](../../packages/sdk/src/external-controller.ts) · [Signed PDA example](../../tests/rpc-contract/open-liquidity/trader.ts)

## Read and value a position

Read a coherent account set at one commitment, verify account owners, schema, discriminators, canonical addresses, domain, configured market and revisions, then check mark age, confidence, funding boundary and default state. The isolated reporting helper accepts already decoded accounts. It performs a market/version check and calculates these quantities in internal units of 10⁻¹² quote atom, with signed lots `q` and authenticated mark `p` in millionths of a quote atom per lot.

| Quantity | Expression |
| --- | --- |
| Exact funded lane capital | `cash × 10¹² + fundedRemainder` |
| Open trading PnL | `q × p × 10⁶ − basis` |
| Funding accrued since checkpoint | `checkpoint − q × fundingIndex` |
| Marked equity at face | Funded lane capital + open PnL + realized trading + realized funding + accrued funding |
| Reservations | `reservations × 10¹²`, a restriction on funded capital already counted |

For a pool, add **accounted** idle cash, root cash and any independently backed owner residual once. Separate pending deposits, historical claims, redemption escrow and unsolicited tokens from capital belonging to current shares. Treat withdrawal capacity as the result of the current clearing operation. A positive mark or a positive unpaid claim does not make tokens available to an investor. An affected market's ordinary payments can be held while independently funded principal remains protected. [Balance-sheet reader](../../examples/open-liquidity/liquidity-vault/src/sheet.rs) · [Examples and private reproduction](../../examples/open-liquidity/README.md)

## Recovery and availability

For maker capital, the controller can top up or release whole atoms subject to actual exposure, reserved amounts, current IM and stress. Supply the authenticated risk snapshot, exposure budget and appropriate risk-page witnesses. The original producer can disappear or lose approval and its owner can still initiate a strictly reducing explicit unwind against another willing maker under the normal fee, price and admission checks. Retain the original claim owner after a flat principal release and wait for payment before retiring a claim-bearing financial account.

For trader capital, restore or rotate a delegate using the owner PDA. Before withdrawal use the appropriate position release or full cross-portfolio checks, including due funding and realized debts. The reference trading mandate allows a permissionless, price-bounded reduction after maturity. A valid resting quote and successful financial admission are still required. Keeper loss alone does not change ownership. [Managed order guard](../../examples/open-liquidity/trading-vault/src/operations.rs) · [Venue custody and replay](durability.md)
