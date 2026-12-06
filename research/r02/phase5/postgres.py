"""Replay the finalized native receipts twice into an isolated local PostgreSQL database."""

import csv
import getpass
import gzip
import io
import json
from pathlib import Path
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent


def main():
    data = json.loads(
        gzip.decompress((HERE / "results/research-final.json.gz").read_bytes())
    )
    rows = []
    discarded = 0
    for r in data["audit"]:
        events = r["events"] or r["revertedEvents"]
        if r["err"] is not None:
            discarded += sum(map(len, events["indexes"].values()))
            continue
        for kind, indices in events["indexes"].items():
            for index, body in zip(indices, events[kind], strict=True):
                rows.append(
                    [
                        r["signature"],
                        index,
                        kind,
                        json.dumps(body, separators=(",", ":")),
                    ]
                )
    assert discarded and len(rows) == len({(s, i) for s, i, _, _ in rows})
    with tempfile.TemporaryDirectory(prefix="r025-pg-", dir="/tmp") as t:
        db = t + "/db"
        subprocess.run(
            ["initdb", "-D", db, "--locale=C", "-A", "trust"],
            check=True,
            stdout=subprocess.DEVNULL,
        )
        subprocess.run(
            [
                "pg_ctl",
                "-D",
                db,
                "-l",
                t + "/server.log",
                "-o",
                f"-h '' -k {t} -p 43461",
                "-w",
                "start",
            ],
            check=True,
        )
        try:
            cli = [
                "psql",
                "-XqAt",
                "-v",
                "ON_ERROR_STOP=1",
                "-h",
                t,
                "-p",
                "43461",
                "-U",
                getpass.getuser(),
                "postgres",
            ]
            sql = io.StringIO()
            sql.write(
                "BEGIN; CREATE TEMP TABLE staged(signature text, log_index int, kind text, payload jsonb);\n"
            )
            sql.write(
                "CREATE TABLE market_execution (LIKE staged INCLUDING ALL, PRIMARY KEY(signature, log_index));\n"
            )
            sql.write("COPY staged FROM STDIN WITH (FORMAT CSV);\n")
            csv.writer(sql, lineterminator="\n").writerows(rows)
            sql.write("\\.\n")
            for _ in range(2):
                sql.write(
                    "INSERT INTO market_execution SELECT * FROM staged ON CONFLICT DO NOTHING;\n"
                )
            sql.write("SELECT count(*) FROM market_execution;\n")
            sql.write(
                "SELECT count(*) FROM ((SELECT * FROM staged EXCEPT SELECT * FROM market_execution) UNION ALL (SELECT * FROM market_execution EXCEPT SELECT * FROM staged)) d; COMMIT;\n"
            )
            result = subprocess.run(
                cli, input=sql.getvalue(), text=True, capture_output=True, check=True
            )
            assert result.stdout.splitlines() == [str(len(rows)), "0"], result.stdout
        finally:
            subprocess.run(["pg_ctl", "-D", db, "-m", "fast", "-w", "stop"], check=True)
    report = dict(
        server=subprocess.check_output(["postgres", "--version"], text=True).strip(),
        projected=len(rows),
        discarded=discarded,
        passes=2,
        conflicting_payloads=0,
    )
    (HERE / "results/postgres.json").write_text(json.dumps(report, indent=2) + "\n")
    print(report)


if __name__ == "__main__":
    main()
