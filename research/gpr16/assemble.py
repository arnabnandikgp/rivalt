"""Make an isolated clearing image from the pinned release. Refuse source drift."""

from pathlib import Path
import subprocess

root = Path(__file__).resolve().parents[2]
here = Path(__file__).resolve().parent
base = "64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a"
paths = ["Cargo.toml", "Cargo.lock", "crates", "programs", "tests/fixtures/test-oracle"]
out = root / "target/gpr16-bank"


def git(*args):
    return subprocess.check_output(["git", *args], cwd=root)


if git("diff", base, "--", *paths):
    raise RuntimeError("control inputs changed")
for name in (
    git("ls-tree", "-r", "--name-only", base, "--", *paths).decode().splitlines()
):
    dst = out / name
    dst.parent.mkdir(parents=True, exist_ok=True)
    data = (root / name).read_bytes()
    if not dst.exists() or dst.read_bytes() != data:
        dst.write_bytes(data)

src = out / "programs/clearing/src"


def edit(file, old, new):
    path = src / (file + ".rs")
    text = path.read_text()
    if text.count(old) != 1:
        raise ValueError((file, old))
    path.write_text(text.replace(old, new))


# Fixed local enrollment and pre-funded receipts on the settlement PDA.
edit(
    "contexts",
    "    pub dust_subatoms: u128,\n    pub sequence: u64,",
    """    pub dust_subatoms: u128,
    pub sequence: u64,
    pub participants: [Address; 8],
    pub opened: [u64; 8],
    pub receipts: [u64; 8],
    pub kinds: [u8; 8],
    pub priority: u64,
    pub losses: u64,
    pub impairments: u64,""",
)
edit("execution/mod", "mod accounts;", "mod accounts;\nmod recovery;")
(src / "execution/recovery.rs").write_bytes((here / "recovery.rs").read_bytes())
edit(
    "execution/mod",
    "    a.validate_extra_pages(&c.layout, &shards)?;",
    """
    if c.market.id == recovery::ID16 {
        require!(trader.isolated.is_some() && c.margin.kind==0 && chunk.is_none(), Fault::Mode);
        let (idx,mut book)=withdrawal::settlement_shard(a, *c.domain.address(), c.market.id)?;
        book.observe(c.record.financial,0,trader.slot.q.into(),selected.fills.trader.position.q)?;
        for (i,m) in nominees.iter().enumerate() {
            if let Some(f)=selected.fills.makers[i] {
                if selected.allocation.lots[i]==0 {continue;}
                book.observe(m.record.financial,1,m.position.core.q.into(),f.position.q)?;
            }
        }
        advance(&mut book.sequence)?;
        a.write(idx,&book)?;
    }
    a.validate_extra_pages(&c.layout, &shards)?;""",
)
edit(
    "execution/takeover",
    "    let quantity = a.position.core.q;",
    """    if a.market.id == recovery::ID16 {
        require!(!committed, Fault::Mode);
        shard.observe(a.record.financial,0,a.position.core.q.into(),allocation.trader_flat.q)?;
        shard.observe(a.receiver_record.financial,backstop::BACKSTOP,a.receiver_position.core.q.into(),valuation.receiver_after.q)?;
    }
    let quantity = a.position.core.q;""",
)

edit(
    "lib",
    "        require!(ip.cash == 0 && ip.core.clear(), Fault::Obligation);",
    "        require!(ip.core.market!=14 && ip.cash == 0 && ip.core.clear(), Fault::Obligation);",
)
# Disable the unused position writers on this disposable binary.
for name in [
    "liquidate_cohort",
    "materialize_receipt",
    "finalize_receipt",
    "place_resting_order",
    "begin_cross_liquidation",
    "liquidate_cross_leg",
    "record_cross_deficit",
    "release_backstop",
    "retire_maker_lane",
]:
    body = (src / "lib.rs").read_text()
    start = body.index("    pub fn " + name + "(")
    header = body[start : body.index("{", start) + 1]
    edit("lib", header, header + "\n        require!(false, Fault::Profile);")
edit("lib", "pub fn authorize_emergency_adl(", "pub fn gpr_permit(")
edit("lib", "pub fn adl_pair(", "pub fn gpr_cut(")
adl = src / "execution/adl.rs"
body = adl.read_text()
i = body.index("pub struct ExecuteAdlPair")
a = body.index('    #[account(seeds=[b"risk_snap"', i)
body = body[:a] + body[a:].replace("#[account(seeds=", "#[account(mut,seeds=", 1)
i = body.index("    let pool = i128::try_from(a.settlement.pool_subatoms)")
j = body.index("#[derive(Accounts)]\npub struct EnterDefaultRecovery", i)
body = (
    body[:i]
    + """    recovery::cut(a, &mut pages, snapshot, now.time)
}

"""
    + body[j:]
)
body = body.replace("AdlAuthorized", "RecoveryPermitted")
adl.write_text(
    body.replace(
        "fn ordinary_receiver_available(", "pub(super) fn ordinary_receiver_available("
    )
)
# Convert backed, flat awards only inside an actual authorized claim payment.
edit(
    "execution/settlement",
    "        let (idx, ip) = load_isolated(&mut a, *c.margin.address(), target, &c.layout, &c.record)?;",
    """        let (idx, mut ip) = load_isolated(&mut a, *c.margin.address(), target, &c.layout, &c.record)?;
        if target==recovery::ID16 {
            if let Action::Pay {requested, minimum}=action {
                recovery::redeem(&mut a,c,&mut ip,requested,minimum)?;
            }
        }""",
)
edit(
    "execution/settlement",
    "            c.risk.ordinary_snapshot(now, c.market_state.revision)?",
    """            if target==recovery::ID16 && c.margin.mode==0 {
                c.risk.current_snapshot(now,c.market_state.revision)?
            } else { c.risk.ordinary_snapshot(now, c.market_state.revision)? }""",
)
