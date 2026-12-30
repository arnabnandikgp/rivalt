"""Compare the UInt64 cash stage to FV07B's integer oracle and Rust host adapter."""

from collections import Counter
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / "formal"), str(ROOT / "tests/reference")]
from cases import custody


def cases():
    reference = [(row, result) for row, result in custody.cases() if row[0] == 0]
    if len({row for row, _ in reference}) != 3000:
        raise SystemExit("Review changes to the FV07B cash grid")
    yield from reference

    # Additional boundary pairs. Inputs are tag, cash, active, fees, settlement,
    # vault, amount, withdraw. Expected outputs are cash, active and vault.
    cap, high = custody.CAP, custody.MAX
    yield (0, 5, 7, 2, 3, 12, 5, 1), (0, 2, 7)
    yield (0, 5, 7, 2, 3, 12, 6, 1), None
    yield (0, 5, 7, 2, 3, 11, 1, 0), None
    yield (0, 5, 7, 2, 3, 12, 1, 0), (6, 8, 13)
    yield (0, 5, 7, 2, 3, high-1, 1, 0), (6, 8, high)
    yield (0, 5, 7, 2, 3, high-1, 2, 0), None
    yield (0, 5, 7, 2, 3, high, 1, 1), (4, 6, high-1)
    yield (0, 2, cap-6, 2, 3, cap, 1, 0), (3, cap-5, cap+1)
    yield (0, 2, cap-6, 2, 3, cap, 2, 0), None
    yield (0, 2, cap-5, 2, 3, cap, 1, 1), (1, cap-6, cap-1)
    # A wrapped sum of allocations would be tiny. Even a withdrawal that
    # restores the cap must fail when the opening state is invalid.
    yield (0, 2, 3, high, 1, 5, 1, 1), None
    yield (0, 2, 3, 1, high, 5, 1, 1), None
    yield (0, 2, cap-4, 2, 3, cap+1, 1, 1), None


def replay(command, directory, data):
    output = subprocess.check_output(command, cwd=directory, input=data, text=True)
    return [None if line == "reject" else tuple(map(int, line.split()))
            for line in output.splitlines()]


def main():
    fixtures = list(cases())
    data = "".join(" ".join(map(str, row)) + "\n" for row, _ in fixtures)
    lean = replay(["lake", "env", "lean", "-DwarningAsError=true", "--run",
                   "audit/CashReplay.lean"], ROOT / "onchain-lean", data)
    rust = replay(["cargo", "run", "--quiet", "--locked", "-p", "rivalt-v03-core",
                   "--features", "unified", "--example", "formal_finance", "--",
                   "custody"], ROOT, data)
    counts = Counter()
    for (row, expected), actual, host in zip(fixtures, lean, rust, strict=True):
        if actual != expected or host != expected:
            raise SystemExit(f"{row}\nreference {expected}\nLean {actual}\nRust {host}")
        counts["withdraw" if row[-1] else "deposit",
               "refused" if expected is None else "accepted"] += 1
    if len(counts) != 4:
        raise SystemExit("Need both outcomes in each direction")
    print("Cash stage", len(fixtures), "matched", dict(sorted(counts.items())))


if __name__ == "__main__":
    main()
