from graphlib import CycleError
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from build_proofs import dependencies, schedule


class ProgramBuild(unittest.TestCase):
    def test_dependency_order(self):
        graph = {"root": ["a", "b"], "a": ["common"], "b": ["common"], "common": []}
        for workers in (1, 3):
            built = []

            def build(name):
                self.assertTrue(set(graph[name]).issubset(built))
                built.append(name)

            schedule(graph, workers, build)
            self.assertCountEqual(graph, built)

    def test_refusal(self):
        built = []

        def build(name):
            built.append(name)
            raise RuntimeError(name)

        with self.assertRaisesRegex(RuntimeError, "leaf"):
            schedule({"root": ["leaf"], "leaf": []}, 3, build)
        self.assertEqual(built, ["leaf"])
        with self.assertRaises(CycleError):
            schedule({"a": ["b"], "b": ["a"]}, 1, build)
        self.assertEqual(built, ["leaf"])

    def test_audit_matches_closure(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "ProgramProofs.lean").write_text("import A\n")
            (root / "A.lean").write_text("import Lean\nimport Venue.Owner\nimport B\n")
            (root / "B.lean").write_text("import LeanSVM.CPI\n")
            audit = root / "CheckOwner.lean"
            audit.write_text("unless [`A, `B].contains mod")
            self.assertEqual(dependencies(root), {"ProgramProofs": ["A"], "A": ["B"], "B": []})
            for names in ("`A", "`A, `B, `C", "`A, `B, `B"):
                audit.write_text(f"unless [{names}].contains mod")
                with self.assertRaises(ValueError):
                    dependencies(root)


if __name__ == "__main__":
    unittest.main()
