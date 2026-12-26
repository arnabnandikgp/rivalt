"""Keep the private instruction delta separate from every published schema."""
import json
import sys
from pathlib import Path

directory = Path(sys.argv[1])
private = directory / "clearing-recovery.json"
family = dict(instructions={"resume_isolated"}, events={"IsolatedResumed"},
              types={"IsolatedResumed"}, accounts=set(), errors=set())
base = None
for path in sorted(directory.glob("clearing*.json")):
    if path == private:
        continue
    doc = json.loads(path.read_text())
    for section, names in family.items():
        doc[section] = [row for row in doc[section] if row["name"] not in names]
    if path.stem == "clearing-unified":
        base = doc
    path.write_text(json.dumps(doc, indent=2, ensure_ascii=False))
delta = json.loads(private.read_text())
for section, names in family.items():
    rows = delta[section]
    if [r for r in rows if r["name"] not in names] != base[section]:
        raise ValueError("Recovery changed shared " + section)
    delta[section] = [r for r in rows if r["name"] in names]
    if {r["name"] for r in delta[section]} != names:
        raise ValueError("Missing recovery " + section)
private.write_text(json.dumps(delta, indent=2, ensure_ascii=False))
