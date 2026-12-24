"""Generate only the local research bank. Use the direct GPR11 writer."""

import os
from pathlib import Path
import runpy

here = Path(__file__).resolve().parent
os.environ["GPR11_FUSED"] = "0"
parent = runpy.run_path(str(here.parent / "gpr11/assemble.py"))
edit, collect = parent["edit"], parent["collect"]


def change(before, after):
    edit(collect, before, after)


edit("ticks", "12 * TICKS + 8", "12 * TICKS + 193 + 8")
edit("ticks", "fn stamp(", (here / "discovery.rs").read_text() + "\nfn stamp(")
change(
    "    let m = &c.margin;\n    if m.kind != 0",
    """    let m = &c.margin;
    if m.kind == 0 && c.risk.default_epoch == 0 && generation == 1
        && ((loc == OLD_SHORT && m.id != 33)
            || (loc == OLD_LONG && ip.cash != 55)) {
        let j = a.page(c.layout.market, c.record.shard, loc)?;
        ticks::hint(&mut a.views[j], ip.margin)?;
    }
    if m.kind != 0""",
)
before = (here.parent / "gpr11/coverage.rs").read_text()
change(
    before[before.index("#[inline(never)]\nfn cover") :],
    (here / "partition.rs").read_text() + "\n" + (here / "exception.rs").read_text(),
)
# The extra cash belongs to a cold long. Keep the 55 test for certification.
change(
    "1 => (55, 1, 120, OLD_LONG),",
    "1 if (55..=58).contains(&ip.cash) => (ip.cash, 1, 120, OLD_LONG),",
)
change(
    "mode==2 && cursor==0 && sequence==c.risk.sequence",
    "mode==2 && sequence==c.risk.sequence",
)
change(
    "cover(&mut a,c)?;\n    seal_offset(&mut a,c,wallet)",
    """let exact = exceptions(&mut a,c,cursor)?;
    cover(&mut a,c,&exact)?;
    seal_offset(&mut a,c,wallet,&exact)""",
)
change(
    "fn seal_offset(a: &mut Accounts, c: &mut OffsetWave, wallet: Address)",
    "fn seal_offset(a: &mut Accounts, c: &mut OffsetWave, wallet: Address, exact: &Exceptions)",
)
change(
    "let expected = (53 * n - 1) * SCALE + difference;",
    """let adjustment = exact.extra[0]+exact.extra[1];
    let expected = (53 * n - 1 + adjustment) * SCALE + difference;
    require!(!exact.paired || exact_pair(expected, need+1), Fault::Obligation);""",
)
change(
    "fn freeze(a: &mut Accounts, c: &OffsetWave, n: i128, m: i128)",
    "fn freeze(a: &mut Accounts, c: &OffsetWave, n: i128, m: i128, exact: &Exceptions)",
)
change("cash <= 23 * n", "cash <= 26 * n")
change(
    "cash == 23 * count - (cell.q - count)",
    "Some(cash) == bump_cash(23 * count - (cell.q - count), exact.extra[shard as usize], count)",
)
change(
    "(n, n + 1, 23 * n - 1)", "(n, n + 1, 23 * n - 1 + exact.extra[0]+exact.extra[1])"
)
change(
    "let grouped = freeze(a, c, n, m)?;", "let grouped = freeze(a, c, n, m, exact)?;"
)
