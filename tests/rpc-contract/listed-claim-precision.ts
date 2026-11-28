// A normal funded market stays active throughout this measurement. Replay the
// actual positions and the finalized funding window at the same reference prices.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdirSync, writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
import type {Address} from '@solana/kit';
import * as sdk from '@rivalt/sdk';
import type {AccountState} from '../../packages/indexer/src/account-projection.js';
import {json} from '../../packages/indexer/src/events.js';
import type {qualifyListedFunding} from './listed-funding.js';

const scale = 1_000_000_000n;

export async function sampleClaimPrecision(publisher: Awaited<ReturnType<typeof qualifyListedFunding>>, intervalSeconds = 3n) {
  const tilted = await publisher.sampleActive(151n);
  const neutral = await publisher.sampleActive(150n, intervalSeconds);
  assert.equal(tilted.referencePrice, 150n);
  assert.equal(tilted.oracle.fundingBase, 0n);
  assert.equal(tilted.oracle.premiumScaled, 750_000_000n);
  assert.equal(neutral.oracle.premiumScaled, 0n);
  const through = neutral.oracle.sampledAt < tilted.oracle.heldUntil ? neutral.oracle.sampledAt : tilted.oracle.heldUntil;
  const seconds = through - tilted.oracle.sampledAt;
  assert(seconds > 0n && seconds <= 6n);
  const index = 750_000_000n * seconds / 3_600n;
  assert.equal(neutral.fundingIndexScaled, index);
  return {seconds, index};
}

export async function auditClaimPrecision(rpc: Pick<sdk.UserRpc, 'call'>, directory: string, state: AccountState, trader: Address, book: Address,
  funding: Address, window: Awaited<ReturnType<typeof sampleClaimPrecision>>) {
  assert(state.venue && state.custody && state.safety?.mode === 1 && !state.safety.paused);
  const listed = state.listedBooks?.[book];
  const listedMarket = state.listedFunding?.[funding]?.values;
  assert(listed && listedMarket && listedMarket.fundingIndexScaled === String(window.index));
  const values = [...state.venue.markets.map(key => state.markets[key]), listedMarket];
  assert.deepEqual(values.map(m => m.referencePrice), ['60000', '30000', '150']);
  const ledgers = [...Object.values(state.ledgers).sort((a,b) => a.marketIndex - b.marketIndex), listed];
  assert.equal(ledgers.length, 3);
  const rows = state.members.map(key => {
    const root = state.roots[key];
    const bytes = state.listedPositions?.[key];
    const positions = new Map(root.positions.map((position, index) => [index, position]));
    if (bytes) {
      const records = sdk.decodeListedRecords(Buffer.from(bytes, 'hex'), sdk.listedMarginCapacity(root), true).records;
      for (const record of records) {
        assert.equal(record.market, 2);
        positions.set(record.market, {lots:String(record.lots),virtualScaled:String(record.virtualScaled),
          fundingCheckpointScaled:String(record.fundingCheckpointScaled),generation:String(record.generation)});
      }
    }
    const claims = values.map((value, index) => {
      const position = positions.get(index);
      if (!position) return 0n;
      const fundingDelta = BigInt(value.fundingIndexScaled) - BigInt(position.fundingCheckpointScaled);
      return BigInt(position.virtualScaled) + BigInt(position.lots) * (BigInt(value.referencePrice) * scale - fundingDelta);
    });
    return {id:root.id, cash:root.cash, claims};
  });
  assert.equal(rows.length, 12);
  assert.equal(new Set(rows.map(row=>row.id)).size, rows.length);
  const markets = ledgers.map((ledger, id) => ({id, pool:ledger.settlement, insurance:ledger.insurance, fees:ledger.fees}));
  const snapshot = {markets, market_roster:markets.map(m => m.id), roster:rows.map(r => r.id),
    rows, vault:state.custody.allocatedVault};
  const source = directory + '/listed-claim-precision.json';
  writeFileSync(source, json({book:snapshot, trader:state.roots[trader].id, seconds:window.seconds, fundingIndex:window.index}));
  const accounts = await rpc.call('getMultipleAccounts', [state.members, {encoding:'base64', commitment:'finalized'}]);
  const accountDir = resolve(directory, 'claim-precision-accounts');
  mkdirSync(accountDir);
  assert.equal(accounts.value.length, rows.length);
  for (const [ordinal, account] of accounts.value.entries()) {
    assert.equal(account.owner, sdk.CLEARING_PROGRAM_ADDRESS);
    const label = rows[ordinal].claims.some(claim => claim % scale !== 0n) ? 'fractional' : 'whole';
    writeFileSync(accountDir + '/' + state.members[ordinal] + '.' + label, Buffer.from(account.data[0], 'base64'));
  }
  const loaderTest = execFileSync('cargo', ['test', '--locked', '--offline', '-p', 'clearing', '--lib',
    '--features', 'listed-venue-default', 'read_finalized_claim_precision_accounts', '--', '--ignored'], {
      encoding:'utf8', stdio:['ignore','pipe','pipe'], env:{...process.env, RIVALT_CLAIM_ACCOUNT_DIR:accountDir,
        RIVALT_CLAIM_VENUE:state.custody.venue, RIVALT_CLAIM_FUNDING_INDEX:String(window.index)},
    });
  assert.match(loaderTest, /test result: ok\. 1 passed/);
  execFileSync('python3', ['tests/financial/compare_listed_claim_precision.py', source], {stdio:'inherit'});
}
