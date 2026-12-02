import { readFileSync } from "node:fs";
import { rootNodeFromAnchor } from "@codama/nodes-from-anchor";
import { createFromRoot } from "codama";
import { renderVisitor } from "@codama/renderers-js";

const idl = JSON.parse(readFileSync("v03/idl/clearing.json", "utf8"));
const codama = createFromRoot(rootNodeFromAnchor(idl));
await codama.accept(
  renderVisitor("packages/sdk", {
    generatedFolder: "src/generatedV03",
    kitImportStrategy: "rootOnly",
    importExtension: "js",
    syncPackageJson: false,
  }),
);
