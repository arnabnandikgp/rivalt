import SweepWindow

namespace Program.SweepSelected
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd CollectPayPaid CashAccountsRead CashEntry
open CollectFunding CollectPoolLocator WithdrawBuffers
variable {s t u base : SvmState} {ctx a r l cur : Ptr} {e : Env} {dir : RiskWire.Directory} {c : Context}
    {st out : Cross.Stage} {keys : RiskWire.Keys} {i total prior : Nat}
    {x : Row} {xs rows : List Row} {f : Custody.State} {d : Layout} {p : Slots} {b : Book}
    {entries : List Raw} {used : List Key}

open SweepWindow CollectWitness
variable (w : Window d p b s st (x::xs))
include w

theorem size (orig : Sized d b.xs)
    (width : ∀ a ∈ b.xs, a.account.key = keys.settlement → a.data.length = 88)
    {pool : Raw} (sel : RiskWire.lookup st.remaining keys.settlement = some pool) :
    d.size keys.settlement = 88 ∧ pool.data.length = 88 := by
  obtain ⟨mem,eq⟩ := RiskWire.lookup_bound sel
  have key : keys.settlement ∈ st.remaining.map (·.account.key) := List.mem_map.mpr ⟨_,mem,eq⟩
  rw [← w.register.same] at key
  obtain ⟨a,ha,hit⟩ := List.mem_map.mp key
  have len := (orig _ ha).trans (width _ ha hit)
  rw [hit] at len
  exact ⟨len,(w.bank.sizes pool mem).symm.trans (eq ▸ len)⟩

theorem charged (orig : Sized d b.xs)
    (width : ∀ a ∈ b.xs, a.account.key = keys.settlement → a.data.length = 88)
    (start : (lp p).toNat+76 ≤ d.base)
    (hi : b.ctx.toNat+160 ≤ 0x400000000)
    (cap : b.xs.length ≤ 64) (dist : (b.xs.map (·.account.key)).Nodup)
    (links : CollectShardCheck.Links s b.ctx (slot b.p i) b.e b.c.domain.key x.market)
    (addr : CollectShard.Derived s b.ctx (slot b.p i) keys.settlement)
    (market : x.market = RiskWire.marketAt st.margin i)
    (leg : x.leg = RiskWire.readLeg st.margin i)
    (before : CollectCarry.Before s b.ctx b.p r (lp p) st.margin i b.c.margin.key x total prior f) :
    CollectPair.Inputs s b.ctx b.p r (lp p) b.e b.c st keys i x total prior f := by
  have v := view w before.below hi cap dist
  refine .inr ⟨_,before,v,links,addr,market,leg,fun _ sel => (size w orig width sel).2,?_⟩
  intro pool sel dest t op
  have room := before.space
  have ptr := resolve v w.bank.positions (by omega) addr sel op
  have base := d.low keys.settlement (by rw [(size w orig width sel).1];decide)
  rw [ptr]
  omega

end Program.SweepSelected
