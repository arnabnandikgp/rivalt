// Read the clearing effect of each successful order at its finalized block index.
import assert from 'node:assert/strict';
import {readdirSync, readFileSync} from 'node:fs';
import {join} from 'node:path';
import {getProgramDerivedAddress} from '@solana/kit';
import {CLEARING_PROGRAM_ADDRESS} from '@rivalt/sdk';
import {decodeAccountInvocations} from '../../packages/indexer/src/account-events.js';

const directory = process.argv[2];
const read = (name: string) => JSON.parse(readFileSync(join(directory, name), 'utf8'));
const {binding} = read('sql-wallet-contention-snapshot.json');
assert.equal(binding.program, CLEARING_PROGRAM_ADDRESS);
const [eventAuthority] = await getProgramDerivedAddress({
  programAddress: CLEARING_PROGRAM_ADDRESS,
  seeds: [Buffer.from('__event_authority')],
});
const [window] = read('contention-windows.json').windows;
const successful = new Map<string, number>();
for (const row of window.entries) {
  if (row.signature && row.error === null) successful.set(row.signature, row.blockIndex);
}
const decoded = new Map();
for (const name of readdirSync(directory).filter(name => /^transaction-\d+\.json$/.test(name))) {
  const receipt = read(name);
  const signature = receipt.transaction.signatures[0];
  const index = successful.get(signature);
  if (index === undefined) continue;
  assert.equal(receipt.meta.err, null);
  const events = decodeAccountInvocations(signature, receipt, index, {...binding, eventAuthority})
    .flatMap(invocation => invocation.events).filter(event => event.type === 'LiquidityRouteFeeRecorded');
  assert.equal(events.length, 1);
  const {marketState, side, lots, grossQuote, fee, legs} = events[0].data;
  decoded.set(signature, {market: marketState.index, side, lots, gross: grossQuote, fee,
    fundingIndexScaled: marketState.fundingIndexScaled,
    legs: legs.map(({instance, lots, gross}: {instance: number; lots: string; gross: string}) => ({instance, lots, gross}))});
}
assert.equal(decoded.size, successful.size);
console.log(JSON.stringify(Object.fromEntries(decoded), (_, value) => typeof value === 'bigint' ? String(value) : value));
