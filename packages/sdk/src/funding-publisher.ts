import { address, type Address } from '@solana/kit';
import { fromBase64, requireValue } from './wallet-client.js';

export const ACCOUNT_CLOCK = address('SysvarC1ock11111111111111111111111111111111');
export type LiquidityAccountMap = ReadonlyMap<Address, { owner: string; executable: boolean; data: [string, string] } | null>;

/** D76 snapshot digest v1: SHA256(UTF8(JSON([domain, context-slot decimal,
 * key-sorted [key,owner,executable,base64-bytes] rows; missing accounts are null]))).
 * Retain the rows locally for audit. This digest is a reference, never a proof. */
export async function fundingSnapshotDigest(contextSlot: bigint, accounts: LiquidityAccountMap) {
  const rows = [...accounts].sort(([left], [right]) => left < right ? -1 : left > right ? 1 : 0)
    .map(([key, value]) => [key, value ? [value.owner, value.executable, value.data[0]] : null]);
  const bytes = new TextEncoder().encode(JSON.stringify(['rivalt-funding-snapshot-v1', contextSlot.toString(), rows]));
  return new Uint8Array(await crypto.subtle.digest('SHA-256', bytes));
}

export function fundingClock(accounts:LiquidityAccountMap) {
  const rawClock = accounts.get(ACCOUNT_CLOCK);
  requireValue(rawClock?.owner === 'Sysvar1111111111111111111111111111111111111' && !rawClock.executable
    && rawClock.data[1] === 'base64', 'Invalid funding Clock owner.');
  const clockBytes = fromBase64(rawClock.data[0]);
  requireValue(clockBytes.length === 40, 'Invalid funding Clock layout.');
  const clock = new DataView(clockBytes.buffer, clockBytes.byteOffset, clockBytes.byteLength);
  const slot = clock.getBigUint64(0, true), now = clock.getBigInt64(32, true);
  return {slot,now};
}
