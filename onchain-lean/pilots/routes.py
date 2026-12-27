"""Export the unchanged FV07E Python reference, with no compiler or Rust dependency."""

import json
from pathlib import Path
import sys

root = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(root / "tests/reference"), str(root / "formal")]
from cases import routing


def route_vectors():
    for row, outcome in routing.cases():
        if outcome is None:
            # Masking the winner is a distinct refusal only when the page
            # would have made the order executable.
            _, covered = routing.evaluate(*row[:-1], 0)
            error = 7002 if row[-1] and covered else 7003
        elif outcome[0] == routing.SEARCH_LIMIT:
            error = 7001
        else:
            error = None
        yield [row, error, None if error else outcome]


if __name__ == "__main__":
    print(json.dumps(list(route_vectors())))
