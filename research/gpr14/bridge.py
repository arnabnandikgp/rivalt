"""Compile the optional unified financial-core control entirely under target."""

from pathlib import Path
from shutil import copyfile

base = Path(__file__).resolve().parent
out = base.parents[1] / "target/gpr14-bridge/source"
(out / "src").mkdir(parents=True, exist_ok=True)
src = base / "bank"


def once(s, a, b):
    assert s.count(a) == 1
    return s.replace(a, b)


lib = (src / "src/lib.rs").read_text()
lib = once(lib, "matches!(op, 1 | 2 | 4)", "matches!(op, 1 | 2 | 4 | 10)")
lib = once(lib, "op == 4 && get(&r, 64) == 2", "matches!(op,4|10) && get(&r,64)==2")
lib = once(lib, "match op {", "match op { 10=>route(&mut r,&mut p,i,&d[11..])?,")
(out / "src/lib.rs").write_text(lib + (base / "bridge.rs").read_text())
copyfile(src / "src/math.rs", out / "src/math.rs")
(out / "Cargo.toml").write_text(
    once(
        (src / "Cargo.toml").read_text(),
        "[dependencies]",
        '[dependencies]\nrivalt-v03-core={path="../../../crates/financial-core",features=["unified"]}',
    )
)
lock = once(
    (src / "Cargo.lock").read_text(),
    ' "pinocchio",',
    ' "pinocchio",\n "rivalt-v03-core",',
)
(out / "Cargo.lock").write_text(
    lock + '\n[[package]]\nname = "rivalt-v03-core"\nversion = "0.3.0"\n'
)
