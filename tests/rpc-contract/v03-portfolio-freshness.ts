/** T25 uses the signed three-position E07 bank. Age one authenticated hedge before withdrawal. */
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import type { Address, Instruction } from "@solana/kit";
import { TOKEN_PROGRAM_ADDRESS } from "@solana-program/token";
import type { Keypair } from "@solana/web3.js";
import { FailedTransactionMetadata } from "litesvm";
import * as c from "@rivalt/sdk/v03";
import * as o from "@rivalt/sdk/v03-test-oracle";
import { forkFundingBank, signBankTransaction } from "./v03-funding-bank.js";
import {
  assertInstructionError,
  svmInstructionError,
} from "./instruction-errors.js";
import type { WireRpc } from "./wire.js";
type Market = {
  id: number;
  market: Address;
  state: Address;
  risk: Address;
  feed: Address;
  funding?: Address;
};
export function refreshPortfolioMark(input: {
  domain: Address;
  market: Address;
  marketState: Address;
  risk: Address;
  feed: Address;
  funding?: Address;
}) {
  return input.funding
    ? c.getRefreshFundingMarkInstruction({ ...input, funding: input.funding })
    : c.getRefreshRiskSnapshotInstruction(input);
}
export async function verifyPortfolioFreshness(
  rpc: WireRpc,
  dir: string,
  domain: Address,
  markets: Market[],
  instruction: Instruction,
  payer: Keypair,
  owner: Keypair,
  reporter: Keypair,
) {
  const keys = [
    ...new Set([
      payer.address,
      reporter.address,
      ...instruction.accounts!.map((m) => m.address),
      ...markets.flatMap((x) =>
        x.funding ? [x.feed, x.market, x.funding] : [x.feed, x.market],
      ),
    ]),
  ].filter((k) => k !== TOKEN_PROGRAM_ADDRESS);
  const result = await rpc.call("getMultipleAccounts", [
    keys,
    { encoding: "base64", commitment: "confirmed" },
  ]);
  const svm = forkFundingBank({
    keys: keys.filter((_, i) => result.value[i]),
    accounts: result.value.filter(Boolean),
  });
  const bytes = (k: Address) => {
    const a = svm.getAccount(k);
    assert(a.exists, k);
    return Buffer.from(a.data);
  };
  const states = instruction
    .accounts!.filter((m) => (m.role & 1) !== 0 && m.address !== owner.address)
    .map((m) => m.address);
  const tracked = states.map(bytes);
  const snapshots = markets.map((x) =>
    c.getMarketRiskEntryDecoder().decode(bytes(x.risk)),
  );
  const clock = svm.getClock();
  clock.slot = BigInt(result.context.slot) + 4001n;
  clock.unixTimestamp =
    snapshots.reduce(
      (last, r) => (r.publishTime > last ? r.publishTime : last),
      0n,
    ) + 1n;
  svm.setClock(clock);
  async function refresh(x: Market) {
    const src = o.getLocalMarkDecoder().decode(bytes(x.feed));
    const risk = c.getMarketRiskEntryDecoder().decode(bytes(x.risk));
    for (const [ix, signers] of [
      [
        o.getPublishInstruction({
          authority: reporter,
          feed: x.feed,
          expected: src.sequence,
          price: risk.price,
          confidence: 0n,
        }),
        [reporter],
      ],
      [
        refreshPortfolioMark({
          domain,
          funding: x.funding,
          market: x.market,
          risk: x.risk,
          marketState: x.state,
          feed: x.feed,
        }),
        [],
      ],
    ] as const) {
      const { tx } = await signBankTransaction(svm, payer, [ix], [...signers]);
      const outcome = svm.sendTransaction(tx);
      assert(
        !(outcome instanceof FailedTransactionMetadata),
        outcome.toString(),
      );
    }
  }
  await refresh(markets[0]);
  await refresh(markets[2]);
  const attempt = async () =>
    svm.sendTransaction(
      (await signBankTransaction(svm, payer, [instruction], [owner])).tx,
    );
  const stale = await attempt();
  assert(stale instanceof FailedTransactionMetadata);
  assertInstructionError(
    svmInstructionError(stale),
    6018,
    "stale ETH across otherwise current portfolio",
  );
  assert.deepEqual(states.map(bytes), tracked);
  await refresh(markets[1]);
  const admitted = await attempt();
  assert(!(admitted instanceof FailedTransactionMetadata), admitted.toString());
  writeFileSync(
    dir + "/portfolio-freshness.json",
    JSON.stringify(
      {
        sourceSlot: result.context.slot,
        heldMarkets: markets.map((x) => x.id),
        staleMarket: markets[1].id,
        staleSlots: String(clock.slot - snapshots[1].publishSlot),
        error: 6018,
        rollbackAccounts: states.length,
        withdrawalAfterRefresh: true,
      },
      null,
      2,
    ),
  );
}
