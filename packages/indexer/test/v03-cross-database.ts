import pg from "pg";

/** A new connection for each observation exercises worker restart from durable state. */
export async function withCandidateDatabase<T>(
  work: (db: pg.Client) => Promise<T>,
) {
  const db = new pg.Client({
    connectionString: process.env.RIVALT_DATABASE_URL,
  });
  await db.connect();
  try {
    return await work(db);
  } finally {
    await db.end();
  }
}
