import assert from "node:assert/strict";
/** Scope runtime-emitted bytes to their actual program frame before IDL decoding. */
export function programData(
  meta: { err: unknown; logMessages: string[] },
  program: string,
) {
  const stack: string[] = [];
  const scoped: { index: number; bytes: Buffer }[] = [];
  for (const [index, line] of meta.logMessages.entries()) {
    const invoked = /^Program (\w+) invoke \[(\d+)\]$/.exec(line);
    if (invoked) {
      assert.equal(Number(invoked[2]), stack.length + 1);
      stack.push(invoked[1]);
      continue;
    }
    if (line.startsWith("Program data: ") && stack.at(-1) === program) {
      scoped.push({ index, bytes: Buffer.from(line.slice(14), "base64") });
    }
    const ended = /^Program (\w+) (success|failed:.*)$/.exec(line);
    if (ended) assert.equal(stack.pop(), ended[1]);
  }
  if (!meta.err) assert.equal(stack.length, 0);
  return scoped;
}
