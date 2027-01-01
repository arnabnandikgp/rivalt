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
            guard = "unless modules.contains mod do continue"
            def source(second="`B", groups="reviewedModules0 ++ reviewedModules1"):
                return (
                    "private def reviewedModules0 : List Name := [`A]\n"
                    f"private def reviewedModules1 : List Name := [{second}]\n"
                    f"let modules : Std.HashSet Name := Std.HashSet.ofList ({groups})\n"
                )

            audit.write_text(source() + guard + "\n`unrelated")
            self.assertEqual(dependencies(root), {"ProgramProofs": ["A"], "A": ["B"], "B": []})
            for names in ("", "`B, `C", "`B, `B"):
                audit.write_text(source(names) + guard)
                with self.assertRaises(ValueError):
                    dependencies(root)
            for groups in ("reviewedModules0", "reviewedModules0 ++ reviewedModules0"):
                audit.write_text(source(groups=groups) + guard)
                with self.assertRaisesRegex(ValueError, "groups disagree"):
                    dependencies(root)
            audit.write_text(source())
            with self.assertRaisesRegex(ValueError, "Missing audit module check"):
                dependencies(root)


if __name__ == "__main__":
    unittest.main()
