import { fundLocalWallet } from "./local-sol.js";
/** L06. Register new markets on a fork of signed schema-6 funding accounts.
 * Probe the same one-leg withdrawal without changing that portfolio between measurements. */
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import {
  getProgramDerivedAddress,
  getU32Encoder,
  lamports,
  type Address,
} from "@solana/kit";
import { Keypair } from "@solana/web3.js";
import { getTokenDecoder } from "@solana-program/token";
import { FailedTransactionMetadata } from "litesvm";
import * as v from "@rivalt/sdk/v03";
import { withWithdrawalAccounts } from "@rivalt/sdk/v03-execution";
import { getV03MarginDecoder } from "@rivalt/sdk/v03-preparation";
import { forkFundingBank, signBankTransaction } from "./v03-funding-bank.js";
import { payerKey } from "./harness.js";
const root = process.env.RIVALT_RUN_DIR!,
  bank = JSON.parse(readFileSync(root + "/funding/bank.json", "utf8"));
const svm = forkFundingBank(bank),
  payer = await payerKey(),
  governance = await local("governance"),
  owner = await local("custody-owner");
function local(name: string) {
  return Keypair.fromSeed(
    createHash("sha256")
      .update("rivalt/v0.3/local-only/" + name)
      .digest(),
  );
}
function bytes(key: Address) {
  const a = svm.getAccount(key);
  assert(a.exists, key);
  return Buffer.from(a.data);
}
const domain = v.getDomainDecoder().decode(bytes(bank.domain)),
  initialCount = domain.nextMarket;
assert.equal(domain.version, 6);
const clock = svm.getClock(),
  risk = v.getMarketRiskEntryDecoder().decode(bytes(bank.risk));
clock.slot = BigInt(bank.slot);
clock.unixTimestamp = risk.publishTime;
svm.setClock(clock);
fundLocalWallet(svm, governance.address, lamports(10_000_000_000n));
const margin = bank.financial[0];
const withdraw = withWithdrawalAccounts(
  v.getWithdrawInstruction({
    ...bank.gateway,
    owner,
    domain: bank.domain,
    margin,
    amount: 1n,
  }),
  [{ id: bank.id, state: bank.marketState, risk: bank.risk }],
);
const footprint = bank.financial.map((a: Address) => bytes(a));
const wallet = () =>
  getTokenDecoder().decode(bytes(bank.gateway.wallet)).amount;
const cash = () => getV03MarginDecoder(6).decode(bytes(margin)).cash;
const walletBefore = wallet(),
  cashBefore = cash();
const results = [];
let rent = 0n;
for (let added = 0; added <= 1000; added++) {
  let listing;
  if (added) {
    const id = initialCount + added - 1,
      mid = getU32Encoder().encode(id);
    const [market, state] = await Promise.all(
      ["market", "mstate"].map((seed) =>
        getProgramDerivedAddress({
          programAddress: v.RIVALT_V03_CLEARING_PROGRAM_ADDRESS,
          seeds: [seed, mid],
        }).then(([key]) => key),
      ),
    );
    const ix = v.getListMarketInstruction({
      governance,
      protocol: bank.protocol,
      domain: bank.domain,
      market,
      marketState: state,
      id,
      crossEligible: 1,
    });
    const tx = await signBankTransaction(svm, payer, [ix], [governance]);
    const result = svm.sendTransaction(tx.tx);
    assert(!(result instanceof FailedTransactionMetadata), result.toString());
    const m = svm.getAccount(market),
      s = svm.getAccount(state);
    assert(m.exists && s.exists);
    assert.equal(v.getMarketDecoder().decode(m.data).id, id);
    assert.equal(v.getMarketStateDecoder().decode(s.data).market, market);
    rent += m.lamports + s.lamports;
    listing = {
      cu: Number(result.computeUnitsConsumed()),
      bytes: tx.wire.length,
      rent: String(m.lamports + s.lamports),
      data: m.data.length + s.data.length,
    };
  }
  if (![0, 1, 10, 100, 1000].includes(added)) continue;
  assert.equal(
    v.getDomainDecoder().decode(bytes(bank.domain)).nextMarket,
    initialCount + added,
  );
  assert.deepEqual(
    bank.financial.map((k: Address) => bytes(k)),
    footprint,
  );
  const tx = await signBankTransaction(svm, payer, [withdraw], [owner]);
  const sim = svm.simulateTransaction(tx.tx);
  assert(!(sim instanceof FailedTransactionMetadata), sim.toString());
  const meta = sim.meta(),
    m = tx.signed.transaction.message,
    loaded = meta.toString().match(/loaded_accounts_data_size: (\d+)/);
  assert(loaded);
  results.push({
    additionalMarkets: added,
    registryCount: initialCount + added,
    aggregateRent: String(rent),
    listing,
    withdrawal: {
      cu: Number(meta.computeUnitsConsumed()),
      bytes: tx.wire.length,
      accounts: m.staticAccountKeys.length,
      writable:
        m.staticAccountKeys.length -
        m.header.numReadonlySignedAccounts -
        m.header.numReadonlyUnsignedAccounts,
      loaded: Number(loaded[1]),
    },
  });
  if (added === 1000) {
    const done = svm.sendTransaction(tx.tx);
    assert(!(done instanceof FailedTransactionMetadata), done.toString());
    assert.equal(done.computeUnitsConsumed(), meta.computeUnitsConsumed());
  }
}
assert.equal(wallet(), walletBefore + 1n);
assert.equal(cash(), cashBefore - 1n);
writeFileSync(
  root + "/funding/market-count.json",
  JSON.stringify(results, null, 2),
);
console.log(JSON.stringify(results));
