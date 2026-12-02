// Deterministic public loopback fixtures. Refuse overwriting an existing file.
import { createHash, createPrivateKey, createPublicKey } from "node:crypto";
import { writeFileSync } from "node:fs";
const [role, file] = process.argv.slice(2);
if (!["clearing", "maker-a", "maker-b", "timed-oracle"].includes(role) || !file)
  throw Error("Unknown v0.3 local program");
const seed = createHash("sha256")
  .update("rivalt/v0.3/local-only/" + role)
  .digest();
const key = createPrivateKey({
  format: "der",
  type: "pkcs8",
  key: Buffer.concat([
    Buffer.from("302e020100300506032b657004220420", "hex"),
    seed,
  ]),
});
const pub = createPublicKey(key)
  .export({ format: "der", type: "spki" })
  .subarray(-32);
writeFileSync(file, JSON.stringify([...seed, ...pub]), {
  flag: "wx",
  mode: 0o600,
});
