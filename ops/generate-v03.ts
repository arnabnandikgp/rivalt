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
    const backstop = new Set([
      "register_backstop",
      "request_backstop_exit",
      "release_backstop",
    ]);
    const takeover = new Set(["prepare_trader_residual", "liquidate_isolated"]);
    const insuredTakeover = "liquidate_isolated_insured";
    // Both entries use the same four-field Borsh struct. Keep the public
    // flattened arguments published when Codama only saw one use of it.
    const guard = idl.types.find(
      (type: { name: string }) => type.name === "TakeoverGuard",
    );
    for (const ix of idl.instructions) {
      if (ix.name !== "liquidate_isolated" && ix.name !== insuredTakeover)
        continue;
      if (
        ix.args.length !== 1 ||
        ix.args[0].type.defined.name !== guard.name ||
        guard.type.kind !== "struct"
      )
        throw new Error("Unexpected individual takeover argument layout");
      ix.args = guard.type.fields;
    }
    const instructions = idl.instructions as { name: string }[];
    idl.instructions = [
      ...instructions.filter(
        (ix) =>
          !insurance.has(ix.name) &&
          !backstop.has(ix.name) &&
          !takeover.has(ix.name) &&
          ix.name !== insuredTakeover,
      ),
      ...instructions.filter((ix) => insurance.has(ix.name)),
      ...instructions.filter((ix) => backstop.has(ix.name)),
      ...instructions.filter((ix) => takeover.has(ix.name)),
      ...instructions.filter((ix) => ix.name === insuredTakeover),
    ];
    for (const [field, name] of [
      ["accounts", "BackstopCapacity"],
      ["events", "BackstopChanged"],
      ["accounts", "IndividualClosure"],
      ["accounts", "TraderResidualBalance"],
      ["events", "IsolatedTakenOver"],
      ["events", "TakeoverInsured"],
    ]) {
      const rows: { name: string }[] = idl[field];
      idl[field] = [
        ...rows.filter((row) => row.name !== name),
        ...rows.filter((row) => row.name === name),
      ];
    }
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
