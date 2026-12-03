"""Run the v0.3 Kani harnesses or reconcile complete transcripts against the Rust source."""
import argparse
from pathlib import Path
import re
import subprocess

CORE = Path(__file__).resolve().parents[1] / "crates/financial-core"
PROOF = re.compile(r"#\[kani::proof\]\s*(?:#\[[^\n]+\]\s*)*fn\s+(\w+)")
Z3 = {"k20_recovery_product_is_monotone", "k20_recovery_valuation_interpolates_only_withheld_claims"}


def inventory():
    names = [name for source in sorted((CORE / "src").rglob("*.rs"))
             for name in PROOF.findall(source.read_text())]
    if not names or len(names) != len(set(names)) or not Z3 <= set(names):
        raise ValueError("Unrecognized or duplicate proof inventory")
    return set(names)


def verify(names, directory):
    directory.mkdir(parents=True, exist_ok=True)
    logs = []
    for solver, selected in (("minisat", names - Z3), ("z3", Z3)):
        log = directory / f"kani-{solver}.log"
        command = ["cargo", "kani", "--manifest-path", str(CORE / "Cargo.toml"),
                   "--features", "durable-intents", "--solver", solver, "--output-format", "terse"]
        for name in sorted(selected):
            command.extend(["--harness", name])
        with log.open("w") as out:
            subprocess.run(command, stdout=out, stderr=subprocess.STDOUT, check=True)
        logs.append(log)
    return logs


def reconcile(names, logs):
    results = {}
    for log in logs:
        transcript = log.read_text()
        sections = re.split(r"^Checking harness ([\w:]+)\.\.\.$", transcript, flags=re.M)
        for qualified, result in zip(sections[1::2], sections[2::2]):
            name = qualified.split("::")[-1]
            checks = re.search(r"\*\* (\d+) of (\d+) failed(?: \((\d+) unreachable\))?", result)
            covers = re.search(r"\*\* (\d+) of (\d+) cover properties satisfied", result)
            if (name in results or name not in names or not checks or not covers
                    or "VERIFICATION:- SUCCESSFUL" not in result
                    or int(checks[1]) != 0 or int(checks[2]) == 0
                    or int(covers[1]) == 0 or covers[1] != covers[2]):
                raise ValueError(f"Incomplete, failed or duplicate verification for {name} in {log}")
            results[name] = int(checks[2]), int(checks[3] or 0), int(covers[1])
    if set(results) != names:
        raise ValueError(f"Missing harnesses: {', '.join(sorted(names - results.keys()))}")
    print("harness,checks,unreachable_checks,satisfied_covers")
    for name in sorted(results):
        print(name, *results[name], sep=",")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group(required=True)
    modes.add_argument("--run", type=Path, metavar="LOG_DIRECTORY")
    modes.add_argument("--logs", type=Path, nargs="+", metavar="TRANSCRIPT")
    args = parser.parse_args()
    names = inventory()
    reconcile(names, args.logs or verify(names, args.run))
