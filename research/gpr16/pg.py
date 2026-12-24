"""Private, disposable PostgreSQL socket. No connection to a developer database."""

from pathlib import Path
import os
import subprocess
import sys
import tempfile

os.chdir(Path(__file__).resolve().parents[2])
with tempfile.TemporaryDirectory(dir="/tmp", prefix="rivalt16-") as root:
    data = root + "/db"
    subprocess.run(
        ["initdb", "-D", data, "--no-locale", "-E", "UTF8", "--auth=trust"],
        check=True,
        stdout=subprocess.DEVNULL,
    )
    pg = ["pg_ctl", "-w", "-D", data]
    subprocess.run(
        pg
        + [
            "-l",
            root + "/postgres.log",
            "-o",
            f"-h '' -p 54416 -k {root} -c fsync=off",
            "start",
        ],
        check=True,
    )
    try:
        for name in sys.argv[1:]:
            assert name.isalnum()
            subprocess.run(
                ["node", "--import", "tsx", "packages/indexer/test/gpr16.ts"],
                check=True,
                env={
                    **os.environ,
                    "GPR16_SOCKET": root,
                    "RIVALT_RUN_DIR": ".local/" + name,
                },
            )
    finally:
        subprocess.run(pg + ["stop"], check=True)
