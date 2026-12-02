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
  if (name === "clearing") {
    // Codama gives the first use of a PDA seed shape its public helper name.
    // Append the new instruction family after the published schema-2 instructions
    // to preserve both record PDA helpers and existing instruction enum ordinals.
    const insurance = new Set([
      "initialize_insurance_journal",
      "insure_flat_default",
    ]);
    const instructions = idl.instructions as { name: string }[];
    idl.instructions = [
      ...instructions.filter((ix) => !insurance.has(ix.name)),
      ...instructions.filter((ix) => insurance.has(ix.name)),
    ];
  }
  await createFromRoot(rootNodeFromAnchor(idl)).accept(
    renderVisitor("packages/sdk", {
      generatedFolder,
      kitImportStrategy: "rootOnly",
      importExtension: "js",
      syncPackageJson: false,
    }),
  );
}
