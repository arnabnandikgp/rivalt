"""Only the disposable SBF image under target. Refuse ambiguous edits."""

from pathlib import Path
import os
import runpy

here = Path(__file__).resolve().parent
os.environ["RIVALT_GPR9_REBOUND"] = "0"
base = runpy.run_path(str(here.parent / "gpr9/assemble.py"))
edit, claims, collect, recovery = (base[k] for k in ("edit", "claims", "collect", "recovery"))
edit(
    claims,
    "    pub group_members: u32,",
    """    pub reviewed: u32,
    pub reviewed_short: u32,
    pub reviewed_extra: u32,
    pub last_owner: Address,
    pub late_owner: Address,
    pub stamps: [u64;4],
    pub per_short: i128,
    pub extinguished: i128,
    pub cut_units: i128,
    pub dust_units: i128,
    pub group_members: u32,""",
)
# Page-local revision catches changes between batches, including round trips.
edit("ticks", "        8 * TICKS", "        8 * TICKS + 8")
for line in [
    "    let cell = &mut cells[start..start + CELL_BYTES];",
    "    page.occupied &= !(1u64 << location.offset);",
    "    let mut next=old;",
]:
    edit(
        "ticks",
        line,
        ("    stamp(cells)?;" if "cell =" in line else "    stamp(&mut view.try_borrow_mut()?)?;")
        + "\n"
        + line,
    )
edit(
    "ticks",
    "/// Commit the net change",
    """fn stamp(data:&mut [u8])->Result<()> {
    let i=data.len()-8;
    let v=u64::from_le_bytes(data[i..].try_into().map_err(|_|Fault::RiskLayout)?);
    data[i..].copy_from_slice(&v.checked_add(1).ok_or(Fault::Arithmetic)?.to_le_bytes());
    Ok(())
}
/// Commit the net change""",
)
# The existing G1 cross collector checks every wallet leg, including BTC.
mixed = (here.parent / "gpr7/mixed.rs").read_text()
wallet = mixed[
    mixed.index("fn one_wallet(") : mixed.index("#[inline(never)]\npub(super) fn project")
]
general = (
    wallet.replace("a: &TakePositions,", "domain:Address, domain_id:u16, market:u32,")
    .replace("*a.domain.address()", "domain")
    .replace("a.domain.id", "domain_id")
    .replace("a.market.id", "market")
)
edit(
    recovery,
    wallet,
    general
    + """
#[inline(never)]
pub(super) fn collect_peer(accounts:&mut Accounts, domain:Address, id:u16, market:u32, wallet:Address, snap:Snapshot)->Result<u64>{
    let j=accounts.lookup(key(&[b"exec",wallet.as_ref()]),true,Fault::IncompletePortfolio)?;
    let r:ExecutionRecord=accounts.read(j)?;
    require!(r.financial==wallet,Fault::IncompletePortfolio);
    let mut cut=Cut{flat:0,quantum:0,face:0,collected:0,live:vec![],groups:vec![]};
    require!(one_wallet(domain,id,market,accounts,j,r,snap,&mut cut)?==1,Fault::IncompletePortfolio);
    Ok(cut.collected)
}
""",
)
edit(
    recovery,
    "one_wallet(a,accounts,j,r,snap,&mut cut)?",
    "one_wallet(*a.domain.address(),a.domain.id,a.market.id,accounts,j,r,snap,&mut cut)?",
)
edit(
    recovery,
    "    let (check, trading) = class(ip.core.financial()?);",
    "    require!(ip.credit_epoch!=2,Fault::Obligation);\n    let (check, trading) = class(ip.core.financial()?);",
)
# Reuse the resource and generation bindings, distinct guardian signature.
ctx = (here.parent / "gpr9/reopen.rs").read_text()
ctx = ctx[ctx.index("#[derive(Accounts)]") : ctx.index('    #[account(seeds=[b"margin"')]
ctx = ctx.replace("ReconcileWave", "OffsetWave").replace(
    '    #[account(seeds=[b"default_case",funds.domain.address().as_ref(),&funds.market.id.to_le_bytes(),&2u64',
    '    #[account(mut,seeds=[b"default_case",funds.domain.address().as_ref(),&funds.market.id.to_le_bytes(),&2u64',
)
ctx += """    pub guardian: Signer,
    #[account(seeds=[b"role",&funds.domain.id.to_le_bytes(),&funds.market.id.to_le_bytes(),&[adl::GUARDIAN],guardian.address().as_ref()],bump=role.bump,
        constraint=role.domain==*funds.domain.address() && role.version==VERSION && role.tag==adl::GUARDIAN && role.market==funds.market.id && role.key==*guardian.address() && role.enabled==1 @ Fault::Authority)]
    pub role: Box<BorshAccount<Role>>,
}
"""
edit(
    collect,
    "impl ReceiptResources {",
    ctx
    + (here / "math.rs").read_text()
    + "\n"
    + (here / "offset.rs").read_text()
    + "\nimpl ReceiptResources {",
)
edit(
    "lib",
    "    pub fn initialize_insurance_journal(",
    """    pub fn offset_wave(ctx:&mut Context<OffsetWave>, mode:u8,cursor:u32,revision:u64,sequence:u64,late:Address,wallet:Address)->Result<()>{
        require!(cfg!(feature="local-cohort-pages"),Fault::Profile);
        execution::collective::offset_wave(ctx,mode,cursor,revision,sequence,late,wallet)
    }
    pub fn resolve_member(ctx:&mut Context<ManageClaim>, amount:u64)->Result<()>{
        require!(cfg!(feature="local-cohort-pages"),Fault::Profile);
        execution::collective::resolve_member(ctx,amount)
    }
    pub fn initialize_insurance_journal(""",
)
