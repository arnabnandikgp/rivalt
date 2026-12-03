export const hex = (bytes: ArrayLike<number>) => Array.from(bytes, value => value.toString(16).padStart(2, '0')).join('');
export const toBase64 = (bytes: ArrayLike<number>) => btoa(Array.from(bytes, value => String.fromCharCode(value)).join(''));
export function fromBase64(value: string): Uint8Array {
  const decoded = atob(value);
  const bytes = new Uint8Array(decoded.length);
  for (let offset = 0; offset < decoded.length; offset++) bytes[offset] = decoded.charCodeAt(offset);
  return bytes;
}
export function requireValue(condition: unknown, message: string): asserts condition {
  if (!condition) throw new Error(message);
}
export function rpcInteger(value: unknown): bigint {
  requireValue(typeof value === 'number' && Number.isSafeInteger(value) && value >= 0, 'Invalid RPC integer');
  return BigInt(value);
}

export class UserRpc {
  private request = 0;
  constructor(readonly url: string) {}
  async call(method: string, params: unknown[] = []): Promise<any> {
    const id = ++this.request;
    let response: Response;
    try {
      response = await fetch(this.url, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ jsonrpc: '2.0', id, method, params }),
        signal: AbortSignal.timeout(10000),
      });
    } catch {
      throw new Error('RPC unavailable. Refresh to reconcile any signed transaction.');
    }
    requireValue(response.ok, 'RPC request unavailable.');
    const body = await response.json();
    requireValue(body.id === id, 'RPC response identity mismatch.');
    if (body.error)
      throw new Error(
        `RPC ${method} rejected: ${transactionError(body.error.data?.err ?? body.error.message)}`,
      );
    return body.result;
  }
}
export function transactionError(error: any): string {
  const code = error?.InstructionError?.[1]?.Custom;
  if (typeof code === 'number') {
    return `Program rejected instruction ${error.InstructionError[0] + 1} (code ${code}). Check balances, current authority and expiry before preparing again.`;
  }
  return typeof error === 'string' ? error.slice(0, 240) : 'Transaction rejected; no confirmed execution.';
}
