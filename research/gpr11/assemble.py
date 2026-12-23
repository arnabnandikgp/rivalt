"""Build only the disposable bank. Reuse GPR10 financial code with exact splice checks."""

import os
from pathlib import Path
import runpy

here = Path(__file__).resolve().parent
base = runpy.run_path(str(here.parent / "gpr10/assemble.py"))
edit, collect = base["edit"], base["collect"]
edit("ticks", "        8 * TICKS + 8", "        12 * TICKS + 8")
edit(
    "ticks",
    "fn stamp(",
    (here / "math.rs").read_text() + (here / "page.rs").read_text() + "\nfn stamp(",
)
edit(
    "ticks",
    "    stamp(cells)?;",
    """    let mut lower = bound(cells,location)?;
    require!(lower<=old.members,Fault::Backing);
    for change in changes {
        if let Some((value,_))=change.before {
            lower=remove_possible(lower,value.q);
        }
    }
    require!(lower<=next.members,Fault::Backing);
    store_bound(cells,location,lower);
    stamp(cells)?;""",
)
edit(
    "ticks",
    "    cells[at..at + 8].fill(0);",
    "    cells[at..at + 8].fill(0);\n    store_bound(cells,location,0);",
)
line = "    trader.commit(a, c, selected.fills.trader, locations[N])?;"
edit(
    "execution/mod",
    line,
    line
    + """
    if recovery::enabled(c.market.id) {
        if let Some((_, ip))=&trader.isolated {
            collective::certify_fill(a,c,ip,locations[N])?;
        }
    }""",
)
# Refuse untracked reservation writers on the research markets from genesis.
for kind in ("None", "Some(id)"):
    place = f"        execution::resting::place(ctx, terms, route, revision, {kind})"
    edit(
        "lib",
        place,
        "        require!(!matches!(ctx.accounts.market.id,14|15),Fault::Profile);\n" + place,
    )
old = (here.parent / "gpr10/offset.rs").read_text()


def replace_between(start, end, replacement):
    i = old.index(start)
    j = old.index(end, i)
    edit(collect, old[i:j], replacement)


replace_between(
    "#[inline(never)]\nfn check_pages",
    "#[inline(never)]\nfn pivot",
    (here / "coverage.rs").read_text() + "\n",
)
replace_between("        i128::from(e.reviewed)", "e.group_lots == n + 1", "        ")
replace_between(
    "        cursor == e.reviewed",
    "}\n\n// Project a retired",
    """        mode==2 && cursor==0 && sequence==c.risk.sequence, Fault::StaleMembership
    );
    e.late_owner=late;
    cover(&mut a,c)?;
    seal_offset(&mut a,c,wallet)
""",
)
edit(
    collect,
    "who == c.evidence.late_owner",
    """who == c.evidence.late_owner
                && ip.sub_id==0
                && ip.margin==key(&[b"margin",who.as_ref(),&33u32.to_le_bytes()])""",
)
edit(
    collect,
    "        1 => (55, 1, 120, OLD_LONG),",
    """        1 if r.cohort_generation==2 => (23, 2, 88, OLD_LONG),
        1 => (55, 1, 120, OLD_LONG),""",
)


# Optional reuse of the authenticated movement, keeping the direct image
# as the identical-book comparator. The position was checked by load_isolated.
if os.getenv("GPR11_FUSED") == "1":
    edit(
        "execution/membership",
        "impl Movement {",
        """impl Movement {
    pub(super) fn destination(&self,position:Address,l:Location,shard:u16)->Result<usize> {
        let (j,actual,_)=self.new.ok_or(Fault::StaleMembership)?;
        require!(self.position==position && self.shard==shard && l==actual,Fault::StaleMembership);
        Ok(j)
    }""",
    )
    edit(
        "execution/mod",
        "collective::certify_fill(a,c,ip,locations[N])?;",
        """let (_,movement)=moves.iter().find(|(i,_)| *i==N).ok_or(Fault::StaleMembership)?;
            collective::certify_fill(a,c,ip,locations[N],movement)?;""",
    )
    edit(
        collect,
        "    ip: &Isolated,\n    location: Option<(Location, u64)>,",
        "    ip: &Isolated,\n    location: Option<(Location, u64)>,\n    movement: &Movement,",
    )
    edit(
        collect,
        """    // Reuse authentication of the final record, cash and contribution.
    early(ip, &c.record, &c.layout)?;
    let j = a.page(c.layout.market, c.record.shard, loc)?;""",
        """    require!(c.record.indexed==1 && c.record.cohort_generation==generation,Fault::StaleMembership);
    let j=movement.destination(c.record.financial, loc, c.record.shard)?;""",
    )
