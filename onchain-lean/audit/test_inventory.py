"""Mutation tests for the review gates. Never change the actual checkout."""

from pathlib import Path
from tempfile import TemporaryDirectory
import json
import shutil
import unittest

from inventory import AUDIT, ROOT, cancellation_receipts, inventory, progress
from proofs import declarations


RECOVERY_TABLES = (
    "budget_open.tsv", "journal_open.tsv", "prefund.tsv",
    "budget_change.tsv", "backstop_exit.tsv", "market_reserves.tsv", "resume_isolated.tsv",
    "backstop_register.tsv",
    "backstop_release.tsv",
    "top_up_insurance.tsv",
    "sweep_fees.tsv",
    "adl_permit.tsv",
    "flat_default.tsv",
    "default_pending.tsv",
    "default_recovery.tsv",
    "receipt_final.tsv",
    "receipt_material.tsv",
)


class InventoryTests(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.audit = self.root / "onchain-lean/audit"
        for relative in [*json.loads((AUDIT / "scope.json").read_text())["files"],
                         "docs/design/recovery.md", "docs/design/01-architecture-and-math.md",
                         "formal/COVERAGE.md", "onchain-lean/audit/scope.json",
                         "onchain-lean/audit/handlers.tsv", "onchain-lean/lakefile.toml",
                         "onchain-lean/lake-manifest.json", "onchain-lean/lean-toolchain"]:
            dest = self.root / relative
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / relative, dest)
        inventory(self.root, self.audit)
        for name in ("cancel-rust.tsv", "cancel-paired.tsv"):
            shutil.copyfile(AUDIT / name, self.audit / name)
        for name in RECOVERY_TABLES:
            shutil.copyfile(AUDIT / name, self.audit / name)

    def mutate(self, path, before, after, reason):
        p = self.root / path
        s = p.read_text()
        self.assertIn(before, s)
        p.write_text(s.replace(before, after, 1))
        with self.assertRaisesRegex(ValueError, reason):
            inventory(self.root, self.audit)

    def test_new_writer(self):
        self.mutate("programs/clearing/src/lib.rs", "    pub fn deposit(",
                    "    pub fn another() {}\n    pub fn deposit(", "writer inventory")

    def test_disabled_path(self):
        self.mutate("onchain-lean/audit/handlers.tsv", "\trefuse\t", "\treview\t", "resume_isolated")

    def test_features(self):
        self.mutate("programs/clearing/Cargo.toml", 'default = []',
                    'default = ["local-recovery"]', "profile or interface")

    def test_unknown_handler(self):
        self.mutate("onchain-lean/audit/handlers.tsv", "\tquote\t", "\tunknown\t", "review register")

    def test_missing_obligation(self):
        path = "onchain-lean/audit/handlers.tsv"
        row = next(line for line in (self.root / path).read_text().splitlines()
                   if line.startswith("maker\tquote\t"))
        self.mutate(path, row, row.rsplit("\t", 1)[0] + "\t ", "Missing proof obligation for quote")

    def test_review_links(self):
        for name in ("audit/phase2.tsv", "audit/engine.tsv", "audit/capital.tsv", "audit/orders.tsv", "audit/makers.tsv",
                     "audit/placement.tsv", "audit/place-cases.tsv", "audit/FINDINGS.md", "PHASE2.md",
                     "program/CheckOwner.lean", "program/Statements.lean"):
            dest = self.audit.parent / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(AUDIT.parent / name, dest)
        records = inventory(self.root, self.audit)
        progress(records, self.audit)
        table = self.audit / "phase2.tsv"
        header, sample, *_ = table.read_text().splitlines()

        def edit(**changes):
            row = dict(zip(header.split("\t"), sample.split("\t"), strict=True))
            row.update(changes)
            table.write_text(header + "\n" + "\t".join(row.values()) + "\n")

        for change, reason in [
            (dict(state="accepted", replay="-", finding="-"), "Missing replay"),
            (dict(state="accepted", replay="1", finding="F028"), "open finding"),
            (dict(state="blocked", finding="-"), "open finding"),
            (dict(refusal="Absent.refusal"), "refusal proof"),
            (dict(instruction="unregistered"), "signed evidence"),
            (dict(proof_section="Absent"), "review section"),
        ]:
            with self.subTest(change=change), self.assertRaisesRegex(ValueError, reason):
                edit(**change)
                progress(records, self.audit)

    def test_recovery_coverage(self):
        for name in ("engine.tsv", "capital.tsv", "orders.tsv", "makers.tsv", "placement.tsv", "place-cases.tsv"):
            shutil.copyfile(AUDIT / name, self.audit / name)
        records = inventory(self.root, self.audit)
        for name in RECOVERY_TABLES:
            path = self.audit / name
            original = path.read_text()
            header, row = original.splitlines()
            fields = row.split("\t")
            # Preserve the total when inverting the commit requirement so this
            # tests the profile rule independently of the sum check.
            wrong = 1 if name == "resume_isolated.tsv" else 0
            unmatched = str(int(fields[4]) + 1)
            for sample, reason in [
                ("", "Recovery receipt"),
                ("\t".join([*fields[:2], str(wrong), str(int(fields[4]) - wrong), *fields[4:]]),
                 "Incomplete signed comparison"),
                ("\t".join([*fields[:4], unmatched, *fields[5:]]), "Incomplete signed comparison"),
                (row + "\n" + row, "Recovery receipt"),
                ("\t".join(["unknown", *fields[1:]]), "Recovery receipt"),
                ("\t".join([fields[0], "bad", *fields[2:]]), "Signed selector"),
                ("\t".join([*fields[:3], "0", *fields[4:]]), "Incomplete signed comparison"),
                ("\t".join([*fields[:5], "1400001", *fields[6:]]), "Recovery budget"),
            ]:
                path.write_text(header + "\n" + sample + "\n")
                with self.subTest(name=name, sample=sample), self.assertRaisesRegex(ValueError, reason):
                    progress(records, self.audit)
            path.write_text(original)

    def test_capital_coverage(self):
        for name in ("engine.tsv", "capital.tsv", "orders.tsv", "makers.tsv", "placement.tsv", "place-cases.tsv"):
            shutil.copyfile(AUDIT / name, self.audit / name)
        records = inventory(self.root, self.audit)
        table = self.audit / "capital.tsv"
        lines = table.read_text().splitlines()
        for name in ("publish_binding", "enroll_binding", "adjust_maker_capital"):
            table.write_text("\n".join(x for x in lines if not x.startswith(name + "\t")) + "\n")
            with self.subTest(instruction=name), self.assertRaisesRegex(ValueError, "Capital selectors"):
                progress(records, self.audit)
        sample, = [x for x in lines if x.startswith("retire_maker\t")]
        other = [x for x in lines if x != sample]
        for row, reason in [
            ("", "Capital selectors"),
            (sample + "\n" + sample, "Duplicate capital"),
            (sample.replace("retire_maker", "unknown"), "Capital selectors"),
            (sample.replace(sample.split("\t")[1], "bad"), "Signed selector"),
            ("\t".join(sample.split("\t")[:4] + ["0"] + sample.split("\t")[5:]), "Incomplete signed"),
        ]:
            table.write_text("\n".join(other) + "\n" + row)
            with self.subTest(reason=reason), self.assertRaisesRegex(ValueError, reason):
                progress(records, self.audit)

    def test_both_maker_identities(self):
        for name in ("engine.tsv", "capital.tsv", "orders.tsv", "makers.tsv", "placement.tsv", "place-cases.tsv"):
            shutil.copyfile(AUDIT / name, self.audit / name)
        records = inventory(self.root, self.audit)
        table = self.audit / "makers.tsv"
        original = table.read_text()
        lines = original.splitlines()
        for name in ("create_book", "publish", "quote", "manage"):
            table.write_text("\n".join(row for row in lines if f"\t{name}\t" not in row) + "\n")
            with self.subTest(instruction=name), self.assertRaisesRegex(ValueError, "Maker identities"):
                progress(records, self.audit)
        b = next(row for row in lines if row.startswith("maker-b\tpublish\t"))
        fields = b.split("\t")
        for replacement, reason in [
            ("", "Maker identities"),
            ("\t".join(fields[:2] + ["bad"] + fields[3:]), "Signed selector"),
            ("\t".join(fields[:3] + ["0", fields[5]] + fields[5:]), "Incomplete signed comparison"),
        ]:
            table.write_text(original.replace(b, replacement))
            with self.subTest(reason=reason), self.assertRaisesRegex(ValueError, reason):
                progress(records, self.audit)

    def test_order_coverage(self):
        for name in ("engine.tsv", "capital.tsv", "orders.tsv", "makers.tsv", "placement.tsv", "place-cases.tsv"):
            shutil.copyfile(AUDIT / name, self.audit / name)
        records = inventory(self.root, self.audit)
        table = self.audit / "orders.tsv"
        header, row, *others = table.read_text().splitlines()
        fields = row.split("\t")
        for sample, reason in [
            ("", "Order selectors"),
            (row + "\n" + row, "Duplicate order"),
            (row.replace(fields[1], "wrong"), "Signed selector"),
            ("\t".join(fields[:3] + ["0"] + fields[4:]), "Incomplete signed"),
        ]:
            table.write_text("\n".join([header, *others, sample]))
            with self.subTest(reason=reason), self.assertRaisesRegex(ValueError, reason):
                progress(records, self.audit)

    def test_placement_coverage(self):
        for name in ("engine.tsv", "capital.tsv", "orders.tsv", "makers.tsv", "placement.tsv", "place-cases.tsv"):
            shutil.copyfile(AUDIT / name, self.audit / name)
        records = inventory(self.root, self.audit)
        table = self.audit / "placement.tsv"
        profiles = self.audit / "place-cases.tsv"
        original = profiles.read_text()
        header, *rows = table.read_text().splitlines()
        for sample in rows:
            for column, reason in [(1, "Signed selector"), (2, "Placement totals"),
                                   (4, "Incomplete signed"), (5, "Placement totals")]:
                fields = sample.split("\t")
                fields[column] = "0"
                table.write_text((AUDIT / table.name).read_text().replace(sample, "\t".join(fields)))
                with self.subTest(name=fields[0], column=column), self.assertRaisesRegex(ValueError, reason):
                    progress(records, self.audit)
        table.write_text(header + "\n")
        with self.assertRaisesRegex(ValueError, "Placement selectors"):
            progress(records, self.audit)
        shutil.copyfile(AUDIT / table.name, table)
        for token in ("nested\tplace_packed_order", "portfolio\tplace_resting_order"):
            sample = next(row for row in original.splitlines() if row.startswith(token + "\t"))
            for row, reason in [("", "Placement profiles"),
                                (sample + "\n" + sample, "Duplicate placement profile"),
                                (sample.replace(token, "flat\tunknown"), "Placement profile selectors")]:
                profiles.write_text(original.replace(sample, row))
                with self.subTest(group=token, reason=reason), self.assertRaisesRegex(ValueError, reason):
                    progress(records, self.audit)

    def test_cancellation_forms(self):
        receipts = cancellation_receipts(self.audit)
        self.assertEqual({name: (row["commits"], row["refusals"], row["second_bank"])
                          for (_, name), row in receipts.items()},
                         {"cancel_resting_order": (66, 95, 161), "cancel_packed_order": (17, 30, 47)})
        table = self.audit / "cancel-paired.tsv"
        lines = table.read_text().splitlines()
        for profile in ("legacy", "cross"):
            for build in ("pinned", "9958e4c0"):
                table.write_text("\n".join(line for line in lines
                                           if not line.startswith(f"{build}\t{profile}\t")))
                with self.subTest(form=profile, build=build), self.assertRaisesRegex(
                        ValueError, "Cancellation profiles"):
                    cancellation_receipts(self.audit)

    def test_cancellation_coverage(self):
        table = self.audit / "cancel-paired.tsv"
        original = table.read_text()
        _, *rows = original.splitlines()
        row = next(r for r in rows if r.startswith("9958e4c0\tpacked\t"))
        fields = row.split("\t")
        for replacement, reason in [
            ("", "Cancellation profiles"),
            (row + "\n" + row, "Duplicate cancellation control"),
            ("\t".join(fields[:-1] + ["0"]), "Incomplete cancellation replay"),
            ("\t".join(fields[:2] + ["0"] + fields[3:]), "Cancellation Rust totals"),
        ]:
            table.write_text(original.replace(row, replacement))
            with self.subTest(reason=reason), self.assertRaisesRegex(ValueError, reason):
                cancellation_receipts(self.audit)

    def test_missing_import(self):
        root = self.root / "onchain-lean"
        (root / "Venue").mkdir()
        (root / "Venue.lean").write_text("")
        (root / "Venue/New.lean").write_text("namespace Venue.New\nend Venue.New\n")
        with self.assertRaisesRegex(SystemExit, "import"):
            declarations(root, "Venue")


if __name__ == "__main__":
    unittest.main()
