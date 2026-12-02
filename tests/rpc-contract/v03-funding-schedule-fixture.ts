/** Canonical empty funding accounts for the logical and native scheduling workloads. */
import {
  getAddressEncoder,
  getProgramDerivedAddress,
  getU16Encoder,
  getU32Encoder,
  type Address,
  type ReadonlyUint8Array,
} from "@solana/kit";
import * as v from "@rivalt/sdk/v03";
import * as o from "@rivalt/sdk/v03-test-oracle";
import { getMarketRiskEntryEncoder } from "../../packages/sdk/src/generatedV03Cross/index.js";
import { fixtureKey } from "./harness.js";

export async function scheduleFixture(
  start: bigint,
  put: (key: Address, data: ReadonlyUint8Array, owner?: Address) => void,
) {
  const program = v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
    oracleProgram = o.RIVALT_V03_TEST_ORACLE_PROGRAM_ADDRESS;
  const payer = await fixtureKey("funding-schedule-payer"),
    reporter = await fixtureKey("funding-schedule-reporter"),
    oracle = await fixtureKey("funding-schedule-oracle");
  const version = 6,
    count = 100,
    zero = getU16Encoder().encode(0);
  const pda = (
    ...seeds: Parameters<typeof getProgramDerivedAddress>[0]["seeds"]
  ) => getProgramDerivedAddress({ programAddress: program, seeds });
  const [domain, db] = await pda("domain", zero);
  put(
    domain,
    v.getDomainEncoder().encode({
      version,
      bump: db,
      id: 0,
      mint: payer.address,
      vault: payer.address,
      vaultBump: 0,
      signerBump: 0,
      nextMarket: count,
    }),
  );
  async function emptyMarket(id: number) {
    const mid = getU32Encoder().encode(id),
      enc = getAddressEncoder();
    const [
      [market, mb],
      [marketState, sb],
      [risk, rb],
      [funding, fb],
      [accumulator, ab],
      [role, kb],
      [feed, ob],
    ] = await Promise.all([
      pda("market", mid),
      pda("mstate", mid),
      pda("risk_snap", zero, mid),
      pda("fund", mid),
      pda("fund_acc", mid),
      pda("role", zero, mid, Uint8Array.of(1), enc.encode(reporter.address)),
      getProgramDerivedAddress({
        programAddress: oracleProgram,
        seeds: ["mark", enc.encode(oracle.address), mid],
      }),
    ]);
    put(
      market,
      v.getMarketEncoder().encode({
        version,
        bump: mb,
        domain,
        id,
        crossEligible: 1,
        riskFeed: feed,
        initialBps: 1000,
        maintenanceBps: 500,
      }),
    );
    put(
      marketState,
      v
        .getMarketStateEncoder()
        .encode({ version, bump: sb, market, revision: 1, status: 2 }),
    );
    put(
      risk,
      getMarketRiskEntryEncoder().encode({
        version,
        bump: rb,
        profile: 2,
        domain,
        market,
        marketId: id,
        source: feed,
        sourceSequence: 0,
        publishSlot: 0,
        publishTime: 0,
        price: 0,
        confidence: 0,
        confidenceBps: 100,
        configRevision: 1,
        initialBps: 1000,
        maintenanceBps: 500,
        fundingIndex: 0,
        fundingEpoch: 0,
        nextFundingTime: start + 3600n,
        settlementStatus: 0,
        riskPolicyVersion: 1,
        defaultEpoch: 0,
        sequence: 0,
        crossHolds: 0,
        isolatedDefault: false,
      }),
    );
    put(
      role,
      v.getRoleEncoder().encode({
        version,
        bump: kb,
        domain,
        key: reporter.address,
        market: id,
        tag: 1,
        expiry: start + 8000n,
        enabled: 1,
      }),
    );
    put(
      funding,
      v.getMarketFundingEncoder().encode({
        version,
        bump: fb,
        market,
        compressed: false,
        impactAtoms: 150,
        hourlyCapBps: 100,
        maxDeviationBps: 2500,
        universeRevision: 1,
        makers: [1],
        boundaryPrice: 0,
        boundaryPublished: 0,
        boundaryAccepted: 0,
        boundarySource: feed,
        boundarySequence: 0,
        latestAccepted: 0,
        latestAcceptedSlot: 0,
      }),
    );
    put(
      accumulator,
      v.getFundingAccumulatorEncoder().encode({
        version,
        bump: ab,
        market,
        epoch: 0,
        sequence: 0,
        acceptedAt: 0,
        lastRate: 0,
        integral: 0,
        coverage: 0,
        observedSlot: 0,
        observedTime: 0,
        lastDigest: new Uint8Array(32),
      }),
    );
    put(
      feed,
      o.getLocalMarkEncoder().encode({
        version: 1,
        bump: ob,
        authority: oracle.address,
        market: id,
        sequence: 0,
        price: 0,
        confidence: 0,
        slot: 0,
        time: 0,
      }),
      oracleProgram,
    );
    return {
      id,
      domain,
      market,
      marketState,
      risk,
      funding,
      accumulator,
      role,
      feed,
    };
  }
  const markets = await Promise.all(
    Array.from({ length: count }, (_, i) => emptyMarket(i)),
  );
  return { payer, reporter, oracle, domain, markets };
}
