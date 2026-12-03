import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";

function fingerprint() {
  const root = "packages/sdk/src";
  const hash = createHash("sha256");
  function visit(dir) {
    for (const item of readdirSync(dir, { withFileTypes: true }).sort((a, b) =>
      a.name.localeCompare(b.name),
    )) {
      const path = join(dir, item.name);
      if (item.isDirectory()) visit(path);
      else
        hash.update(path).update("\0").update(readFileSync(path)).update("\0");
    }
  }
  for (const dir of readdirSync(root)
    .filter((name) => name.startsWith("generated"))
    .sort())
    visit(join(root, dir));
  return hash.digest("hex");
}
const before = fingerprint();
execFileSync(process.execPath, ["--import", "tsx", "ops/generate-v03.ts"], {
  stdio: "inherit",
});
if (fingerprint() !== before)
  throw Error(
    "Generated SDK differs from the checked-in sources. Review the generated diff.",
  );
