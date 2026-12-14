import { describe, expect, it } from "vitest";
import { address, createNoopSigner } from "@solana/kit";
import {
  controllerCpiAccounts,
  controllerDelegation,
  controllerTraderAddresses,
  isolatedFinancialValue,
} from "./external-controller.js";
import {
  getSetDelegateInstructionDataDecoder,
  type Isolated,
  type MarketRiskEntry,
} from "./generatedUnified/index.js";

const zero = address("11111111111111111111111111111111");
const owner = createNoopSigner(
  address("ComputeBudget111111111111111111111111111111"),
);
const manager = address("SysvarC1ock11111111111111111111111111111111");
describe("program-controlled margin roots", () => {
  it("derives financial records independently of delegate selection", async () => {
    const a = await controllerTraderAddresses(owner.address, 3, 2);
    const b = await controllerTraderAddresses(owner.address, 3, 4);
    expect(a.margin).toBe(b.margin);
    expect(a.crossRecord).toBe(b.crossRecord);
    expect(a.isolatedRecord).not.toBe(b.isolatedRecord);
    await expect(
      controllerTraderAddresses(owner.address, -1, 0),
    ).rejects.toThrow();
  });
  it("keeps the PDA signer inside CPI and binds each role", () => {
    const input = { owner, margin: manager };
    const grant = controllerDelegation(input, {
      account: "trader",
      delegate: manager,
      expiry: 1234n,
      trading: true,
    });
    const decode = getSetDelegateInstructionDataDecoder();
    expect(decode.decode(grant.data)).toMatchObject({
      key: manager,
      flags: 1,
      expiry: 1234n,
    });
    expect(decode.decode(controllerDelegation(input, null).data)).toMatchObject(
      { key: zero, flags: 0, expiry: 0n },
    );
    expect(
      controllerCpiAccounts(owner.address, grant).map((a) => a.role),
    ).toEqual([0, 0, 1]);
    expect(() =>
      controllerDelegation(input, {
        account: "trader",
        delegate: manager,
        expiry: 1n,
        makerUnwind: true,
      }),
    ).toThrow();
    expect(() => controllerCpiAccounts(manager, grant)).toThrow();
  });
  it("separates funded cash, fractional principal, trading profit and due funding", () => {
    const position = {
      version: 7,
      cash: 50n,
      fundedRemainder: 7n,
      core: {
        market: 0,
        q: -2n,
        basis: -180n * 10n ** 12n,
        trading: 3n * 10n ** 12n,
        funding: -4n,
        checkpoint: -20n,
        reservations: 1n,
      },
    } as Isolated;
    const risk = {
      version: 7,
      marketId: 0,
      price: 100_000_000n,
      fundingIndex: 15n,
    } as MarketRiskEntry;
    expect(isolatedFinancialValue(position, risk)).toEqual({
      funded: 50n * 10n ** 12n + 7n,
      openTrading: -20n * 10n ** 12n,
      realizedTrading: 3n * 10n ** 12n,
      realizedFunding: -4n,
      dueFunding: 10n,
      reserved: 10n ** 12n,
      markedEquity: 33n * 10n ** 12n + 13n,
    });
  });
});
