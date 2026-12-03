import { createHash } from 'node:crypto';
export const json = (value: unknown): string => JSON.stringify(value, (_, x) =>
  typeof x === 'bigint' ? x.toString() : x instanceof Uint8Array ? Buffer.from(x).toString('hex') :
    x?.type === 'Buffer' && Array.isArray(x.data) ? Buffer.from(x.data).toString('hex') : x);
export const hash = (value: unknown) => createHash('sha256').update(json(value)).digest('hex');
