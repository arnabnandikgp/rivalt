"""Cross-check the reviewed handler register against Rust, IDLs and the writer contract."""

import csv
import hashlib
import json
from pathlib import Path
import re
import tomllib

AUDIT = Path(__file__).resolve().parent
ROOT = AUDIT.parents[1]


def require(ok, message):
    if not ok:
        raise ValueError(message)


def unique(items, label):
    result = {}
    for key, value in items:
        require(key not in result, f"Duplicate {label}: {key}")
        result[key] = value
    return result


def equal(left, right, what):
    diff = set(left) ^ set(right)
    require(not diff, f"{what} mismatch: {sorted(diff)}")


def handlers(source):
    """Accept the current conventional Anchor module and fail on unsupported declarations."""
    require(source.count("#[program]") == 1, "Expected one #[program] module")
    body = source.split("#[program]")[1].split("\n}")[0]
    names = re.findall(r"^    pub fn (\w+)\(", body, re.M)
    require(len(names) == len(re.findall(r"\bfn\s+", body)), "Review dispatch syntax")
    return unique(((name, True) for name in names), "Rust handler")


def wire(path):
    data = json.loads(path.read_text())
    instructions = unique(((ix["name"], ix) for ix in data["instructions"]), "IDL name")
    for name, ix in instructions.items():
        discriminator = hashlib.sha256(f"global:{name}".encode()).digest()[:8]
        require(bytes(ix["discriminator"]) == discriminator, f"Check discriminator for {name}")
    unique(((bytes(ix["discriminator"]), name) for name, ix in instructions.items()), "discriminator")
    return data["address"], instructions


def writer_groups(contract):
    table = contract.split("## Writer inventory")[1].split("\n## ")[0]
    return unique(((name, row.split("|")[1].strip()) for row in table.splitlines()
                   if row.startswith("| ") for name in re.findall(r"`(\w+)`", row.split("|")[2])),
                  "writer")


def inventory(root=ROOT, audit=AUDIT):
    def read(path):
        return (root / path).read_text()

    ids = [f"I{n:02}" for n in range(1, 24)]
    for file in ["docs/design/01-architecture-and-math.md", "formal/COVERAGE.md"]:
        require(re.findall(r"^\| (I\d+) \|", read(file), re.M) == ids, f"Check I01–23 in {file}")
    writers = writer_groups(read("docs/design/recovery.md"))
    scope = json.loads((audit / "scope.json").read_text())
    with (audit / "handlers.tsv").open() as f:
        rows = unique((((r["program"], r["instruction"]), r)
                       for r in csv.DictReader(f, delimiter="\t")), "handler")
    canon = {}
    for program in ["clearing", "maker"]:
        source = read(f"programs/{program}/src/lib.rs")
        require(re.findall(r'declare_id!\("([A-Za-z0-9]+)"\)', source) ==
                scope["programs"][program], f"Check {program} IDs")
        names = handlers(source)
        if program == "clearing":
            equal(writers, names, "writer inventory")
        address, interfaces = wire(root / ("idl/clearing-unified.json" if program == "clearing"
                                          else "idl/maker.json"))
        require(address == scope["programs"][program][0], f"Wrong IDL for {program}")
        if program == "clearing":
            private_id, private = wire(root / "idl/clearing-recovery.json")
            require(address == private_id and list(private) == ["resume_isolated"]
                    and not private.keys() & interfaces.keys(), "Check private-only operation")
            interfaces.update(private)
        equal(names, interfaces, f"{program} dispatch and IDL")
        for name, ix in interfaces.items():
            canon[program, name] = ix
    equal(rows, canon, "review register")
    require(len(rows) == 92 and len(writers) == 88, "Review baseline size")
    for (program, name), row in rows.items():
        ix = canon[program, name]
        require(row["selector"] == bytes(ix["discriminator"]).hex(), name)
        require(row["family"] == writers.get(name, "Maker pricing"), f"Writer family: {name}")
        require(row["unified"] == ("refuse" if name == "resume_isolated" else "review"), name)
        require(row["pr"] in ("3", "4", "5"), f"Review phase for {name}")
        require(row["obligation"].strip(), f"Missing proof obligation for {name}")
        related = row["invariants"].split()
        require(related and set(related) <= set(ids), f"Unknown invariant for {name}")
        for key, field in [("signers", "signer"), ("writes", "writable")]:
            expected = [a["name"] for a in ix["accounts"] if a.get(field)]
            require(row[key].split() == expected, f"Static {key} changed for {name}")
        require(row["variants"].strip(), f"Review branches for {name}")
    equal(ids, {n for r in rows.values() for n in r["invariants"].split()}, "related invariants")
    # Include nested wire types and feature definitions. A new ABI or feature must be reviewed.
    for path, expected in scope["files"].items():
        require(hashlib.sha256((root / path).read_bytes()).hexdigest() == expected,
                f"Review profile or interface change: {path}")
    toml = tomllib.loads((audit.parent / "lakefile.toml").read_text())
    manifest = json.loads((audit.parent / "lake-manifest.json").read_text())
    pin = scope["compiler"]
    require(len(toml["require"]) == len(manifest["packages"]) == 1, "Review dependencies")
    dep, lock = toml["require"][0], manifest["packages"][0]
    require(dep["git"] == lock["url"] == pin["git"] and
            dep["rev"] == lock["rev"] == lock["inputRev"] == pin["rev"], "Compiler pin mismatch")
    require((audit.parent / "lean-toolchain").read_text().strip() == pin["toolchain"],
            "Unexpected Lean toolchain")
    return rows


def placement_receipts(audit):
    """Only count paired comparisons with a registered whole-entry receipt."""
    with (audit / "placement.tsv").open() as f:
        receipts = unique(((("clearing", row["instruction"]), row)
                           for row in csv.DictReader(f, delimiter="\t")), "placement comparison")
    profiles = {
        "place_packed_order": {"flat", "active", "indexed", "access", "nested"},
        "place_resting_order": {"flat", "active", "portfolio", "access", "nested"},
    }
    equal(receipts, {("clearing", name) for name in profiles}, "Placement selectors")
    with (audit / "place-cases.tsv").open() as f:
        groups = unique((((row["instruction"], row["profile"]), row)
                         for row in csv.DictReader(f, delimiter="\t")), "placement profile")
    equal({name for name, _ in groups}, set(profiles), "Placement profile selectors")
    for (_, name), receipt in receipts.items():
        equal({profile for ix, profile in groups if ix == name}, profiles[name],
              f"Placement profiles for {name}")
        rows = [groups[name, profile] for profile in profiles[name]]
        for field in ("commits", "refusals", "max_lean_cu", "max_rust_cu", "max_bytes", "max_keys"):
            values = [int(row[field]) for row in rows]
            aggregate = max if field.startswith("max_") else sum
            require(min(values) >= 0 and aggregate(values) == int(receipt[field]),
                    f"Placement totals for {name} {field}")
    return receipts


def recovery_receipts(audit):
    """Use the combined fee profile once, keeping the fresh-only control separate."""
    entries = {}
    for file, instruction in (
        ("budget_open.tsv", "initialize_exposure_budget"),
        ("budget_change.tsv", "configure_exposure_budget"),
        ("backstop_exit.tsv", "request_backstop_exit"),
        ("prefund.tsv", "initialize_fee_counter"),
        ("journal_open.tsv", "initialize_insurance_journal"),
        ("market_reserves.tsv", "initialize_market_reserves"),
        ("resume_isolated.tsv", "resume_isolated"),
        ("receipt_material.tsv", "materialize_receipt"),
        ("receipt_final.tsv", "finalize_receipt"),
        ("default_recovery.tsv", "enter_default_recovery"),
        ("default_pending.tsv", "record_default_pending"),
        ("flat_default.tsv", "insure_flat_default"),
        ("adl_permit.tsv", "authorize_emergency_adl"),
        ("sweep_fees.tsv", "sweep_fees"),
        ("top_up_insurance.tsv", "top_up_insurance"),
        ("backstop_release.tsv", "release_backstop"),
        ("backstop_register.tsv", "register_backstop"),
    ):
        with (audit / file).open() as f:
            rows = list(csv.DictReader(f, delimiter="\t"))
        require(len(rows) == 1 and rows[0]["instruction"] == instruction,
                f"Recovery receipt {instruction}")
        row = rows[0]
        for field, limit in (("max_rust_cu", 1_400_000), ("max_lean_cu", 1_400_000),
                             ("max_bytes", 4096), ("max_keys", 64)):
            require(0 < int(row[field]) <= limit, f"Recovery budget {instruction} {field}")
        entries["clearing", instruction] = row
    return entries


def cancellation_receipts(audit):
    """Require both mandate controls. Count each pinned selector only once."""
    def read(name):
        with (audit / name).open() as f:
            return unique((((row["rust"], row["profile"]), row)
                           for row in csv.DictReader(f, delimiter="\t")), "cancellation control")

    rust, paired = read("cancel-rust.tsv"), read("cancel-paired.tsv")
    profiles = {"cross", "legacy", "packed"}
    expected = {(build, form) for build in ("pinned", "9958e4c0") for form in profiles}
    equal(paired, expected, "Cancellation profiles")
    equal(rust, expected, "Cancellation Rust profiles")
    for key, row in paired.items():
        require(dict(row, max_lean_cu="-") == rust[key], f"Cancellation Rust totals {key}")
        commits, refusals, repeats = (int(row[k]) for k in ("commits", "refusals", "repeats"))
        require(0 < commits == repeats <= refusals and 0 < int(row["max_lean_cu"]) <= 1_400_000,
                f"Incomplete cancellation replay {key}")

    receipts = {}
    for name, forms in (("cancel_packed_order", ("packed",)),
                        ("cancel_resting_order", ("legacy", "cross"))):
        # Both margin modes use the same individual-order selector.
        rows = [paired["pinned", form] for form in forms]
        commits = sum(int(row["commits"]) for row in rows)
        refusals = sum(int(row["refusals"]) for row in rows)
        receipts["clearing", name] = dict(
            selector=hashlib.sha256(f"global:{name}".encode()).hexdigest()[:16],
            commits=commits, refusals=refusals, second_bank=commits + refusals)
    return receipts


def progress(records, audit=AUDIT):
    """Check the evidence links. Acceptance itself requires a reviewed replay."""
    with (audit / "engine.tsv").open() as f:
        signed = unique(((("clearing", row["instruction"]), row)
                         for row in csv.DictReader(f, delimiter="\t")), "signed case group")
    with (audit / "capital.tsv").open() as f:
        capital = unique(((("clearing", row["instruction"]), row)
                          for row in csv.DictReader(f, delimiter="\t")), "capital comparison")
    equal(capital, {("clearing", name) for name in
                    ("adjust_maker_capital", "manage_maker_lane", "open_maker_lane", "register_maker", "retire_maker", "reprice_binding", "revoke_binding",
                     "publish_binding", "enroll_binding", "retire_maker_lane",
                     "release_flat_maker_capital")}, "Capital selectors")
    require(signed.keys().isdisjoint(capital), "Duplicate financial and capital comparison")
    signed.update(capital)
    recovery = recovery_receipts(audit)
    require(signed.keys().isdisjoint(recovery), "Duplicate recovery receipt")
    signed.update(recovery)
    with (audit / "orders.tsv").open() as f:
        orders = unique(((("clearing", row["instruction"]), row)
                         for row in csv.DictReader(f, delimiter="\t")), "order comparison")
    equal(orders, {("clearing", name) for name in
                   ("close_order_page", "initialize_resting_order", "initialize_order_page")}, "Order selectors")
    require(signed.keys().isdisjoint(orders), "Duplicate order comparison")
    signed.update(orders)
    placements = placement_receipts(audit)
    require(signed.keys().isdisjoint(placements), "Duplicate placement comparison")
    signed.update(placements)
    cancellations = cancellation_receipts(audit)
    require(signed.keys().isdisjoint(cancellations), "Duplicate cancellation comparison")
    signed.update(cancellations)
    with (audit / "makers.tsv").open() as f:
        makers = unique((((row["identity"], row["instruction"]), row)
                         for row in csv.DictReader(f, delimiter="\t")), "maker comparison")

    def check_signed(key, row):
        require(key in records and row["selector"] == records[key]["selector"], f"Signed selector {key}")
        commits, refusals, compared = (int(row[k]) for k in ("commits", "refusals", "second_bank"))
        # The private reopening selector has no successful transition in local-unified.
        refusal_only = key == ("clearing", "resume_isolated") and records[key]["unified"] == "refuse"
        outcomes = commits == 0 if refusal_only else commits > 0
        require(outcomes and refusals > 0 and commits + refusals == compared,
                f"Incomplete signed comparison {key}")

    for key, row in signed.items():
        check_signed(key, row)
    # Count an instruction once, only after each identity has both outcomes.
    for name in {"publish", "create_book", "quote", "manage"} | {name for _, name in makers}:
        identities = {pid for pid, ix in makers if ix == name}
        equal(identities, {"maker-a", "maker-b"}, f"Maker identities for {name}")
        key = ("maker", name)
        for pid in identities:
            check_signed(key, makers[pid, name])
        signed[key] = makers["maker-a", name]

    with (audit / "phase2.tsv").open() as f:
        reviews = unique((((row["program"], row["instruction"]), row)
                          for row in csv.DictReader(f, delimiter="\t")), "handler review")
    src = audit.parent / "program"
    required = set(re.findall(r"``Program\.([\w.]+)", (src / "CheckOwner.lean").read_text()))
    statements = set(re.findall(r"^#check @Program\.([\w.]+)$",
                                (src / "Statements.lean").read_text(), re.M))
    sections = set(re.findall(r"^### (.+)$", (audit.parent / "PHASE2.md").read_text(), re.M))
    findings = set(re.findall(r"^## (F\d+) ", (audit / "FINDINGS.md").read_text(), re.M))
    counts = dict(accepted=0, pending=0, blocked=0)
    for key, row in reviews.items():
        require(key in signed, f"No signed evidence for {key}")
        require(row["source"] != row["refusal"] and
                {row["source"], row["refusal"]} <= required & statements,
                f"Missing registered source or refusal proof for {key}")
        require(row["proof_section"] in sections, f"Missing review section for {key}")
        require(re.fullmatch("[a-f0-9]{8,40}", row["revision"]), f"Missing revision for {key}")
        state = row["state"]
        require(state in counts, f"Unknown review state for {key}")
        require(row["finding"] in findings if state == "blocked" else row["finding"] == "-",
                f"Check open finding for {key}")
        require(re.fullmatch("[1-9][0-9]*", row["replay"]) or
                (row["replay"] == "-" and state != "accepted"), f"Missing replay for {key}")
        counts[state] += 1
    require(cancellations.keys() <= reviews.keys(), "Missing cancellation receipt review")
    require(placements.keys() <= reviews.keys(), "Missing placement receipt review")
    require(recovery.keys() <= reviews.keys(), "Missing recovery receipt review")
    return dict(total=len(records), signed=len(signed), **counts)


if __name__ == "__main__":
    stats = progress(inventory())
    print(f"{stats['total']} reviewed instruction names, 88 clearing writers, 4 maker handlers, "
          "23 invariant IDs.")
    print(f"Phase 2 signed baseline {stats['signed']}/{stats['total']}. "
          f"Whole-handler reviews accepted {stats['accepted']}/{stats['total']}, "
          f"pending {stats['pending']}, blocked by findings {stats['blocked']}.")
