"""Build the library and inspect the transitive axiom set of its named theorems."""

from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parent
ALLOWED = {"propext", "Quot.sound", "Classical.choice"}


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def main():
    pin = (ROOT / "lean-toolchain").read_text().strip().split(":v")[-1]
    version = subprocess.check_output(["lean", "--version"], cwd=ROOT, text=True)
    require(f"version {pin}," in version, f"Expected Lean {pin}, got {version}")
    print(version.strip(), flush=True)
    subprocess.run(["lake", "build", "--wfail", "Rivalt"], cwd=ROOT, check=True)
    modules = sorted((ROOT / "Rivalt").rglob("*.lean"))
    imports = ["import " + ".".join(p.relative_to(ROOT).with_suffix("").parts) for p in modules]
    require(sorted((ROOT / "Rivalt.lean").read_text().splitlines()) == imports,
            "Root must import every module directly")
    names = []
    for path in modules:
        source = path.read_text()
        ns = re.findall(r"^namespace ([\w.]+)$", source, re.M)
        require(len(ns) == 1, f"Use a single namespace in {path}")
        # Additional source hygiene. The kernel dependency report is authoritative.
        require(not re.search(r"\b(sorry|admit|axiom|native_decide|unsafe)\b", source), path)
        # Read the entire whitespace-delimited name first. Fail on unsupported
        # syntax so the query cannot accidentally refer to a shorter name.
        found = re.findall(r"^theorem (\S+)", source, re.M)
        for name in found:
            require(re.fullmatch(r"[\w'?!]+(?:\.[\w'?!]+)*", name),
                    f"Unsupported Lean name {name!r} in {path}")
        require(found and len(found) == len(re.findall(r"\b(?:lemma|theorem)\b", source)),
                f"Use named top-level theorems in {path}")
        names.extend(f"{ns[0]}.{name}" for name in found)
    require(len(set(names)) == len(names), "Duplicate declaration in proof inventory")
    query = "import Rivalt\n"
    query += "".join(f"#print axioms {name}\n" for name in names)
    report = subprocess.check_output(["lake", "env", "lean", "--stdin"], cwd=ROOT,
                                     input=query, text=True)
    rows = re.split(r"\n(?=')", report.strip())
    rows = [" ".join(line.split()) for line in rows]
    require(len(rows) == len(names), report)
    used = set()
    for name, line in zip(names, rows):
        if line == f"'{name}' does not depend on any axioms":
            continue
        match = re.fullmatch(rf"'{re.escape(name)}' depends on axioms: \[(.*)\]", line)
        require(match, line)
        used.update(match[1].split(", "))
        require(used <= ALLOWED, line)
    coverage = (ROOT / "COVERAGE.md").read_text()
    ids = re.findall(r"^\| (I\d+) \|", coverage, re.M)
    require(ids == [f"I{i:02}" for i in range(1, 24)], "Expected I01–I23 in order")
    for name in re.findall(r"`([^`\n]*)`", coverage):
        require("Rivalt." + name in names, f"Unknown result {name}")
    print(f"{len(names)} theorems across {len(modules)} modules. Axioms {sorted(used)}")


if __name__ == "__main__":
    main()
