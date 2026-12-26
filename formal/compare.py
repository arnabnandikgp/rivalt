"""Compare the executable Lean model to Rust on identical, deterministic vectors."""

from itertools import product
from pathlib import Path
import subprocess

HERE = Path(__file__).resolve().parent
CAP = 10**15
MAX = 2**64 - 1


def vectors():
    bounds = (0, 1, 2, 49, 50, 51, CAP - 1, CAP, CAP + 1, MAX - 1, MAX)
    for s, d, n in product(bounds, repeat=3):
        yield 0, s, d, n
    for q, c, p, r, m in product(range(5), repeat=5):
        for flag in (0, 1):
            yield 1, q, c, p, r, m, flag
    for q, c, p, r, m in product((1, 50, CAP), (0, CAP - 1, CAP, CAP + 1),
                                 (0, 49, 50, 100, CAP, CAP + 1),
                                 (1, 50, CAP, CAP + 1), (0, 1, 50, CAP)):
        yield 1, q, c, p, r, m, 0


def main():
    subprocess.run(["lake", "build", "--wfail", "Rivalt"], check=True, cwd=HERE)
    rows = list(vectors())
    data = "".join(" ".join(map(str, row)) + "\n" for row in rows)

    def run(command, path):
        return subprocess.check_output(command.split(), input=data, text=True, cwd=path).splitlines()

    lean = run("lake env lean --run Compare.lean", HERE)
    rust = run("cargo run --locked --quiet -p rivalt-v03-core --features unified "
               "--example formal_pilot", HERE.parent)
    accepted = [0, 0]
    refused = [0, 0]
    for row, model, real in zip(rows, lean, rust, strict=True):
        if model != real:
            raise SystemExit(f"First difference for {row}, Lean {model!r}, Rust {real!r}")
        (refused if real == "reject" else accepted)[row[0]] += 1
    for i, name in enumerate(("move_funded", "fund")):
        if min(accepted[i], refused[i]) == 0:
            raise SystemExit(f"Missing success or rejection for {name}")
        print(f"{name} matched {accepted[i]} accepted and {refused[i]} refused inputs")


if __name__ == "__main__":
    main()
