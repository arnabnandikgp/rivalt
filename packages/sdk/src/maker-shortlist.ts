type MakerDepth = { id: number; quantity: bigint; gross: bigint };
const min = (left: bigint, right: bigint) => left < right ? left : right;

/** Order fees are monotone in gross. Rank by average price and only admit a
 * preferred maker if the remaining leg slots can still cover the target.
 * Keep an already admitted preview route and pad spare account slots for repricing. */
export function selectMakerIds(books: MakerDepth[], side: 0 | 1, lots: bigint, legs: number, width: number,
    previewIds: readonly number[]): Set<number> {
  const ranked = [...books].sort((left, right) => {
    if ((left.quantity > 0n) !== (right.quantity > 0n)) return left.quantity > 0n ? -1 : 1;
    const difference = left.gross * right.quantity - right.gross * left.quantity;
    if (difference !== 0n) return (difference < 0n) === (side === 0) ? -1 : 1;
    if (left.quantity !== right.quantity) return left.quantity > right.quantity ? -1 : 1;
    return left.id - right.id;
  });
  const selected = new Set(previewIds);
  if (selected.size === 0) {
    // capacity[i][k] is the greatest quantity available from k legs at or after i.
    const capacity = Array.from({ length: ranked.length + 1 }, () => Array<bigint>(legs + 1).fill(0n));
    for (let index = ranked.length - 1; index >= 0; index--) {
      for (let slots = 1; slots <= legs; slots++) {
        const take = ranked[index].quantity + capacity[index + 1][slots - 1];
        const skip = capacity[index + 1][slots];
        capacity[index][slots] = take > skip ? take : skip;
      }
    }
    let remaining = min(lots, capacity[0][legs]);
    for (const [index, book] of ranked.entries()) {
      if (remaining <= 0n) break;
      if (book.quantity + capacity[index + 1][legs - selected.size - 1] < remaining) continue;
      selected.add(book.id);
      remaining -= book.quantity;
    }
  }
  for (const book of ranked) {
    if (selected.size === width) break;
    selected.add(book.id);
  }
  return selected;
}
