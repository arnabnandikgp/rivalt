import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import pg from "pg";
import * as maker from "@rivalt/sdk/v03-maker";
import { programData } from "./v03-program-data.js";
const dir = process.env.RIVALT_RUN_DIR + "/maker-wire";
const read = (file: string) =>
  JSON.parse(readFileSync(dir + "/" + file + ".json", "utf8"));
const run = read("summary"),
  db = new pg.Client({ connectionString: process.env.RIVALT_DATABASE_URL });
const observations: {signature:string;index:number;book:string;sequence:string;anchor:string}[] = [];
for (const [i, check] of run.checks.entries()) {
  const tx = read("transaction-" + i);
  assert.equal(tx.transaction.signatures[0], check.signature);
  assert.deepEqual(tx.meta.err, check.error);
  if (tx.meta.err) continue;
  for (const book of run.result)
    for (const { index, bytes } of programData(tx.meta, book.program)) {
      if (
        bytes
          .subarray(0, 8)
          .equals(Buffer.from(maker.BOOK_CONFIGURED_EVENT_DISCRIMINATOR))
      ) {
        const config = maker.getBookConfiguredEventDecoder().decode(bytes);
        assert.equal(config.book, book.book);
        assert.equal(config.structuralEpoch, 1n);
        continue;
      }
      const event = maker.getPricePublishedEventDecoder().decode(bytes);
      assert.equal(event.book, book.book);
      assert.equal(event.version, 1);
      assert.equal(event.slot, BigInt(tx.slot));
      observations.push({
        signature: check.signature,
        index,
        book: event.book,
        sequence: String(event.sequence),
        anchor: String(event.anchor),
      });
    }
}
assert.equal(observations.length, 4);
await db.connect();
try {
  await db.query(
    "CREATE TABLE IF NOT EXISTS v03_prices(signature text,log_index int,book text,sequence bigint,anchor bigint,PRIMARY KEY(signature,log_index),UNIQUE(book,sequence))",
  );
  for (let pass = 0; pass < 2; pass++) {
    await db.query("BEGIN");
    for (const item of observations) {
      const args = [
        item.signature,
        item.index,
        item.book,
        item.sequence,
        item.anchor,
      ];
      await db.query(
        "INSERT INTO v03_prices VALUES($1,$2,$3,$4,$5) ON CONFLICT DO NOTHING",
        args,
      );
      assert.equal(
        (
          await db.query(
            "SELECT 1 FROM v03_prices WHERE (signature,log_index,book,sequence,anchor)=($1,$2,$3,$4,$5)",
            args,
          )
        ).rowCount,
        1,
      );
    }
    await db.query("COMMIT");
  }
  assert.equal(
    Number((await db.query("SELECT count(*) FROM v03_prices")).rows[0].count),
    4,
  );
  for (const book of run.result) {
    const rows = (
      await db.query(
        "SELECT sequence::text,anchor::text FROM v03_prices WHERE book=$1 ORDER BY v03_prices.sequence",
        [book.book],
      )
    ).rows;
    assert.deepEqual(rows, [
      { sequence: "1", anchor: "1000" },
      { sequence: book.sequence, anchor: book.anchor },
    ]);
  }
  writeFileSync(
    dir + "/postgres.json",
    JSON.stringify({ committedPublications: 4, books: 2, replays: 2 }, null, 2),
  );
} finally {
  await db.end();
}
