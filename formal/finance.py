"""Run each identical input stream against executable Lean, Rust and an independent oracle."""

from collections import Counter
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "tests/reference"))
from cases import custody, loss, risk, routing

GROUPS = {"custody": custody, "risk": risk, "loss": loss, "routing": routing}


def run(group, module):
    cases = list(module.cases())
    data = "".join(" ".join(map(str, row)) + "\n" for row, _ in cases)

    def replay(command, directory):
        result = subprocess.check_output([*command.split(), group], text=True, cwd=directory, input=data)
        return [None if line == "reject" else tuple(map(int, line.split()))
                for line in result.splitlines()]

    spec = replay("lake env lean --run Finance.lean", HERE)
    target = ("rivalt-v03-clearing --features local-unified --example formal_selection"
              if module is routing else "rivalt-v03-core --features unified --example formal_finance")
    host = replay(f"cargo run --quiet --locked -p {target} --", HERE.parent)
    outcomes = Counter()
    for (row, expected), lean, rust in zip(cases, spec, host, strict=True):
        if expected != lean or expected != rust:
            raise SystemExit(f"{group} {row}\nreference {expected}\nLean {lean}\nRust {rust}")
        label = "refused" if expected is None else "accepted"
        if module is routing and expected and expected[0] == routing.SEARCH_LIMIT:
            label = "limit"
        outcomes[row[0], label] += 1
    for tag in module.TAGS:
        if not outcomes[tag, "accepted"] or not outcomes[tag, "refused"]:
            raise SystemExit(f"{group} missing outcome in {tag}")
    if set(module.TAGS) != {tag for tag, _ in outcomes}:
        raise SystemExit(f"Unregistered operation in {group}")
    if module is routing:
        limited = [exp for _, exp in cases if exp and exp[0] == routing.SEARCH_LIMIT]
        blocked = sum(len(exp) > 1 for exp in limited)
        if not blocked or outcomes[1, "limit"]:
            raise SystemExit("Expected budget refusals with feasible Best routes only")
        print("With unlimited admission checks", blocked, "additional fills")
    print(group, len(cases), "matched", dict(sorted(outcomes.items())))


if __name__ == "__main__":
    subprocess.run(["lake", "build", "--wfail", "Rivalt"], cwd=HERE, check=True)
    for name in sys.argv[1:] or GROUPS:
        run(name, GROUPS[name])
