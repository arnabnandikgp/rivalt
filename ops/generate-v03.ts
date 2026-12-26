import { readFileSync, writeFileSync } from "node:fs";
import { rootNodeFromAnchor } from "@codama/nodes-from-anchor";
import { argumentValueNode, createFromRoot, instructionRemainingAccountsNode } from "codama";
import { renderVisitor } from "@codama/renderers-js";

// Preserve Kit's fixed-width wire types while checking values it would silently coerce.
// Refuse to generate if a renderer update changes the expected codec or async argument boundary.
function applyMakerInputChecks(folder: string) {
  const validators = {
    registerMaker: "makerRegistrationInput", manageMakerLane: "makerLaneInput",
    initializeExposureBudget: "makerBudgetInput", configureExposureBudget: "makerBudgetInput",
  };
  for (const [name, validator] of Object.entries(validators)) {
    const path = `packages/sdk/${folder}/instructions/${name}.ts`;
    let source = readFileSync(path, "utf8");
    if (!/\(value\) => \(\{\s*\.\.\.value,/.test(source))
      throw Error("Unrecognized generated instruction encoder for " + name);
    source = source.replace("import {", `import { ${validator} } from "../../v03-maker-inputs.js";\nimport {`);
    source = source.replace(/(\(value\) => \(\{\s*)\.\.\.value,/, `$1...${validator}(value),`);
    if (name === "registerMaker") {
      if (source.split("const args = { ...input };").length !== 3)
        throw Error("Unrecognized registerMaker builder arguments");
      source = source.replaceAll("const args = { ...input };", "const args = makerRegistrationInput(input);");
    }
    writeFileSync(path, source);
  }
}

for (const [name, generatedFolder] of [
  ["clearing-orders", "src/generated"],
  ["clearing-unified","src/generatedUnified"],
  ["clearing-recovery","src/generatedRecovery"],
  ["clearing", "src/generatedV03"],
  ["clearing-exact", "src/generatedV03Exact"],
  ["clearing-cross", "src/generatedV03Cross"],
  ["clearing-orders", "src/generatedV03Orders"],
  ["maker", "src/generatedV03Maker"],
  ["test-oracle", "src/generatedV03TestOracle"],
]) {
  if (process.argv.includes("--unified") && name !== "clearing-unified") continue;
  if (process.argv.includes("--orders") && name !== "clearing-orders") continue;
  const idl = JSON.parse(readFileSync(`idl/${name}.json`, "utf8"));
  const primary = generatedFolder === "src/generated";
  if (name === "clearing-orders" && !primary) {
    // The new Slot field affects both financial account codecs. Publish only the
    // distinct layout and instruction family, preserving existing client APIs.
    const parent = JSON.parse(readFileSync("idl/clearing-cross.json", "utf8"));
    for (const field of ["instructions","accounts","events","errors","types"]) {
      const inherited = new Map<string, unknown>(parent[field].map((row: {name:string}) => [row.name,row]));
      for (const row of idl[field]) {
        if (inherited.has(row.name) && !(field === "types" && row.name === "Slot")
            && JSON.stringify(inherited.get(row.name)) !== JSON.stringify(row))
          throw Error("Unaccounted schema-6 wire change in " + row.name);
      }
      for (const name of inherited.keys())
        if (!idl[field].some((row: {name:string}) => row.name === name))
          throw Error("Missing schema-5 definition " + name);
      const include = field === "types" ? ["Margin","Slot","Isolated","RouteIntent","SignedCandidate"] :
        field === "accounts" ? ["Margin","Isolated"] : [];
      idl[field] = idl[field].filter((row: {name:string}) => !inherited.has(row.name) || include.includes(row.name));
    }
  }
  if (name === "clearing-exact") {
    // Only the isolated position layout differs. Instructions, events and all other
    // account codecs are shared with the generated v0.3 entry point.
    const base = JSON.parse(readFileSync("idl/clearing.json", "utf8"));
    for (const field of ["instructions", "events", "errors", "accounts"]) {
      if (JSON.stringify(idl[field]) !== JSON.stringify(base[field]))
        throw new Error("Exact profile needs distinct " + field);
    }
    const shared = (types: {name:string}[]) => types.filter((type) => type.name !== "Isolated");
    if (JSON.stringify(shared(base.types)) !== JSON.stringify(shared(idl.types)))
      throw new Error("Unexpected exact-profile type change");
    idl.types = idl.types.filter((type: {name:string})=>["Isolated", "Slot"].includes(type.name));
    idl.accounts = idl.accounts.filter((account: {name:string})=>account.name==="Isolated");
    idl.instructions = []; idl.events = []; idl.errors = [];
  }
  if (name === "clearing-cross") {
    const exact = JSON.parse(readFileSync("idl/clearing-exact.json", "utf8"));
    for (const field of ["instructions", "events", "errors", "accounts"]) {
      if (JSON.stringify(idl[field]) !== JSON.stringify(exact[field]))
        throw new Error("Cross profile needs distinct " + field);
    }
    const distinct = ["Margin", "MarketRiskEntry"];
    const shared = (types: { name: string }[]) => types.filter(t => !distinct.includes(t.name));
    if (JSON.stringify(shared(idl.types)) !== JSON.stringify(shared(exact.types)))
      throw new Error("Unexpected cross-profile type change");
    idl.types = idl.types.filter((t: {name:string}) => [...distinct, "Slot"].includes(t.name));
    idl.accounts = idl.accounts.filter((a: {name:string}) => distinct.includes(a.name));
    idl.instructions = []; idl.events = []; idl.errors = [];
  }
  if (name === "clearing" || primary) {
    // Codama gives the first use of a PDA seed shape its public helper name.
    // Append the new instruction family after the published schema-2 instructions
    // to preserve both record PDA helpers and existing instruction enum ordinals.
    const cross = new Set(["begin_cross_liquidation", "collect_cross_debt", "finish_cross_liquidation", "liquidate_cross_leg", "record_cross_deficit"]);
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
    const adl = new Set(["authorize_emergency_adl", "adl_pair", "enter_default_recovery"]);
    const collective = new Set(["liquidate_cohort", "materialize_receipt", "finalize_receipt"]);
    const committed = new Set(["liquidate_committed_lane", "liquidate_committed_lane_insured"]);
    // Both entries use the same four-field Borsh struct. Keep the public
    // flattened arguments published when Codama only saw one use of it.
    const guard = idl.types.find(
      (type: { name: string }) => type.name === "TakeoverGuard",
    );
    for (const ix of idl.instructions) {
      if (ix.name !== "liquidate_isolated" && ix.name !== insuredTakeover && !committed.has(ix.name))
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
          !cross.has(ix.name) && !insurance.has(ix.name) &&
          !backstop.has(ix.name) &&
          !takeover.has(ix.name) &&
          ix.name !== insuredTakeover && !committed.has(ix.name) && !collective.has(ix.name) && !adl.has(ix.name),
      ),
      ...instructions.filter((ix) => insurance.has(ix.name)),
      ...instructions.filter((ix) => backstop.has(ix.name)),
      ...instructions.filter((ix) => takeover.has(ix.name)),
      ...instructions.filter((ix) => ix.name === insuredTakeover),
      ...instructions.filter((ix) => committed.has(ix.name)),
      ...instructions.filter((ix) => collective.has(ix.name)),
      ...instructions.filter((ix) => adl.has(ix.name)),
      ...instructions.filter((ix) => cross.has(ix.name)),
    ];
    for (const [field, name] of [
      ["accounts", "BackstopCapacity"],
      ["events", "BackstopChanged"],
      ["accounts", "IndividualClosure"],
      ["accounts", "TraderResidualBalance"],
      ["events", "IsolatedTakenOver"],
      ["events", "TakeoverInsured"],
      ["events", "CommittedLaneResidual"],
      ["events", "LaneFractionChanged"],
      ["events", "LaneResidualReleased"],
      ["accounts", "LiquidationReceipt"],
      ["accounts", "LiquidationSettlement"],
      ["events", "CohortTakenOver"],
      ["events", "ReceiptMemberSettled"],
      ["events", "ReceiptFinalized"],
      ["accounts", "AdlAuthorization"],
      ["events", "AdlAuthorized"],
      ["events", "AdlPairClosed"],
      ["events", "DefaultRecoveryEntered"],
      ["accounts", "PortfolioLiquidation"],
      ["events", "CrossSessionChanged"],
      ["events", "CrossPayoutGateChanged"],
      ["events", "CrossLegTaken"],
      ["events", "CrossDebtCollected"],
    ]) {
      const rows: { name: string }[] = idl[field];
      idl[field] = [
        ...rows.filter((row) => row.name !== name),
        ...rows.filter((row) => row.name === name),
      ];
    }
  }
  // Preserve the published client event enum when schema 6 gains a compact ADL receipt.
  if (name === "clearing-orders") {
    idl.events.sort((a: { name: string }, b: { name: string }) =>
      Number(a.name === "AdlOrdersReleased") - Number(b.name === "AdlOrdersReleased"));
  }
  // Anchor's field expressions identify accounts through live account data.
  // Codama cannot treat those expressions as literal Solana addresses.
  for (const ix of idl.instructions)
    for (const account of ix.accounts)
      if (account.address?.includes(".")) delete account.address;
  // Keep existing unified account and instruction enum ordinals stable.
  if (name === "clearing-unified") {
    const added = new Set(["initialize_order_page", "close_order_page", "place_packed_order",
      "cancel_packed_order", "execute_packed_order", "OrderPage"]);
    for (const section of ["instructions", "accounts"]) {
      idl[section].sort((a: {name: string}, b: {name: string}) =>
        Number(added.has(a.name)) - Number(added.has(b.name)));
    }
  }
  const root = rootNodeFromAnchor(idl);
  const dynamic = new Set([
    "executeBest", "executeRoute", "placeRestingOrder", "cancelRestingOrder", "executeRestingOrder",
    "adlPair", "collectLoss", "settleProfit", "withdraw", "releasePositionCash",
    "liquidateIsolated", "liquidateIsolatedInsured", "liquidateCommittedLane", "liquidateCommittedLaneInsured",
    "retireMakerLane", "releaseBackstop", "beginCrossLiquidation", "collectCrossDebt",
    "recordCrossDeficit", "finishCrossLiquidation", "liquidateCrossLeg",
  ]);
  if (name === "clearing-unified") {
    for (const instruction of [
      "initializeOrderPage", "placePackedOrder", "cancelPackedOrder", "executePackedOrder",
      "executeBestOfMenu", "sweepFees", "activateLocalMarket",
      "adjustMakerCapital", "releaseFlatMakerCapital", "unwindMaker",
    ]) dynamic.add(instruction);
  }
  const instructions = (root.program.instructions ?? []).map(ix => dynamic.has(ix.name) ? {
    ...ix, remainingAccounts: [
      instructionRemainingAccountsNode(argumentValueNode("readonlyWitnesses"), { isOptional: true }),
      instructionRemainingAccountsNode(argumentValueNode("writableWitnesses"), { isOptional: true, isWritable: true }),
    ],
  } : ix);
  await createFromRoot({...root, program: {...root.program, instructions}}).accept(
    renderVisitor("packages/sdk", {
      generatedFolder,
      kitImportStrategy: "rootOnly",
      importExtension: "js",
      syncPackageJson: false,
    }),
  );
  if (name === "clearing" || primary || name === "clearing-unified") applyMakerInputChecks(generatedFolder);
  if (name === "clearing-orders") {
    const path = `packages/sdk/${generatedFolder}/instructions/placeRestingOrder.ts`;
    const source = readFileSync(path, "utf8");
    const args = /\(value\) => \(\{\s*\.\.\.value,/;
    if (!args.test(source)) throw Error("Unrecognized generated placement encoder");
    writeFileSync(path, source.replace("import {", 'import { checkedOrderPlacement } from "../../v03-order-inputs.js";\nimport {')
      .replace(args, "(value) => ({ ...checkedOrderPlacement(value, " + (primary ? "value.route.genesis" : "value.genesis") + "),"));
    const seedPath = `packages/sdk/${generatedFolder}/pdas/order.ts`;
    const seeds = readFileSync(seedPath, "utf8");
    const seed = "getU64Encoder().encode(seeds.id)";
    if (!seeds.includes(seed)) throw Error("Unrecognized generated order PDA seed");
    writeFileSync(seedPath, seeds.replace("import {", 'import { checkedOrderId } from "../../v03-order-inputs.js";\nimport {')
      .replace(seed, "getU64Encoder().encode(checkedOrderId(seeds.id))"));
  }
  if (name === "clearing-exact") {
    const path = `packages/sdk/${generatedFolder}/accounts/isolated.ts`;
    const source = readFileSync(path, "utf8");
    const decoder = "    getIsolatedDecoder(),";
    if (source.split(decoder).length !== 2) throw Error("Unrecognized typed isolated fetch");
    writeFileSync(path, source.replace("  transformEncoder,", "  transformDecoder,\n  transformEncoder,")
      .replace(decoder, `    transformDecoder(getIsolatedDecoder(), (p, bytes, offset) => {
      if (bytes.length - offset !== getIsolatedSize() || ![3, 4, 5].includes(p.version)
          || !p.discriminator.every((b, i) => b === ISOLATED_DISCRIMINATOR[i])
          || p.fundedRemainder >= 10n ** 12n || p.cash * 10n ** 12n + p.fundedRemainder > 10n ** 27n)
        throw new RangeError("Invalid exact isolated account");
      return p;
    }),`));
  }
}
