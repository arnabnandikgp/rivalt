"""Reduce checked harness output without retaining toolchain paths."""

from pathlib import Path
import re
import sys
from oracle import write


def extract(path):
    log = path.read_text()
    assert "5 successfully verified harnesses, 0 failures, 5 total" in log
    results = {}
    for section in log.split("Checking harness ")[1:]:
        name = section.split("...")[0]
        found = re.search(r"\*\* 0 of (\d+) failed(?: \((\d+) unreachable\))?", section)
        covers = re.search(r"\*\* (\d+) of (\d+) cover properties satisfied", section)
        assert found and covers and covers[1] == covers[2]
        results[name] = dict(
            properties=int(found[1]),
            unreachable=int(found[2] or 0),
            failures=0,
            covers=int(covers[1]),
        )
    assert len(results) == 5 and sum(r["covers"] for r in results.values()) == 11
    return results


if __name__ == "__main__":
    write(Path(sys.argv[2]), extract(Path(sys.argv[1])))
