"""Check module reachability, elaborated statements and transitive dependencies."""

import argparse
from difflib import unified_diff
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
SNAPSHOT = ROOT / "audit/statements.txt"


def check(condition, message):
    if not condition:
        raise SystemExit(message)


def declarations(root, library):
    modules = sorted((root / library).rglob("*.lean"))
    imports = {"import " + ".".join(m.relative_to(root).with_suffix("").parts) for m in modules}
    check(set((root / f"{library}.lean").read_text().splitlines()) == imports,
          f"{library}.lean must import each module directly")
    names, promises = [], []
    for module in modules:
        source = module.read_text()
        check(not re.search(r"\b(sorry|admit|axiom|native_decide|unsafe|skipKernelTC)\b", source),
              f"Unreviewed proof construct in {module}")
        namespaces = re.findall(r"^namespace ([\w.]+)$", source, re.M)
        check(len(namespaces) == 1, f"Expected a single namespace in {module}")
        prefix = namespaces[0] + "."
        found = re.findall(r"^theorem ([\w.?!']+)\s", source, re.M)
        check(len(found) == len(re.findall(r"\b(theorem|lemma)\b", source)),
              f"Use named top-level theorems in {module}")
        names.extend(prefix + item for item in found)
        promises.extend(prefix + item for item in
                        re.findall(r"^def (\w+) : Prop :=", source, re.M))
    check(len(names) == len(set(names)), "Repeated theorem name")
    return names, promises


def run(*args, **kwargs):
    try:
        return subprocess.run(args, cwd=ROOT, check=True, text=True, **kwargs)
    except subprocess.CalledProcessError as failure:
        if failure.stdout:
            print(failure.stdout)
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write-statements", action="store_true",
                        help="Regenerate after review. Inspect the full statement diff.")
    args = parser.parse_args()
    pin = (ROOT / "lean-toolchain").read_text().strip().split(":v")[-1]
    version = run("lean", "--version", capture_output=True).stdout
    check(f"version {pin}," in version, f"Expected Lean {pin}, got {version}")
    existing, _ = declarations(ROOT.parent / "formal", "Rivalt")
    new, promises = declarations(ROOT, "Venue")
    pilots, _ = declarations(ROOT, "Pilot")
    check(len(pilots) == 8, "Review the executable pilot arithmetic")
    check(len(existing) == 87, "Review the inherited theorem inventory")
    check(len(promises) == 9, "Review the public statement inventory")
    run("lake", "build", "--wfail", "Venue")
    run("lake", "env", "lean", "-DwarningAsError=true", "audit/Check.lean")
    # This is a review aid. Matching a printed signature cannot establish the
    # meaning of its definitions. Check.lean separately examines exact types.
    query = ["import Venue"]
    query.extend(f"#check @{name}" for name in sorted(existing + new))
    query.extend(f"#print {name}" for name in sorted(promises))
    report = run("lake", "env", "lean", "-DwarningAsError=true", "--stdin",
                 input="\n".join(query) + "\n", stdout=subprocess.PIPE).stdout
    if args.write_statements:
        SNAPSHOT.write_text(report)
    else:
        before = SNAPSHOT.read_text()
        check(before == report, "".join(unified_diff(before.splitlines(True),
              report.splitlines(True), "reviewed", "current")) + "\nReview statement changes")
    print(f"{len(existing)} inherited and {len(new)} new named results. "
          "No on-chain handler proof is claimed.")


if __name__ == "__main__":
    main()
