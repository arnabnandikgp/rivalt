import { readFileSync } from "node:fs";
import { rootNodeFromAnchor } from "@codama/nodes-from-anchor";
import { createFromRoot } from "codama";
import { renderVisitor } from "@codama/renderers-js";

for (const [name, generatedFolder] of [
  ["clearing", "src/generatedV03"],
  ["maker", "src/generatedV03Maker"],
  ["test-oracle", "src/generatedV03TestOracle"],
]) {
  const idl = JSON.parse(readFileSync(`v03/idl/${name}.json`, "utf8"));
  await createFromRoot(rootNodeFromAnchor(idl)).accept(
    renderVisitor("packages/sdk", {
      generatedFolder,
      kitImportStrategy: "rootOnly",
      importExtension: "js",
      syncPackageJson: false,
    }),
  );
}
