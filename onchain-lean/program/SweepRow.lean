import SweepState

namespace Program.SweepRow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd CollectPayPaid CashAccountsRead CashEntry
open CollectFunding CollectPoolLocator WithdrawBuffers
variable {s t u base : SvmState} {ctx a r l cur : Ptr} {e : Env} {dir : RiskWire.Directory} {c : Context}
    {st out : Cross.Stage} {keys : RiskWire.Keys} {i total prior : Nat}
    {x : Row} {xs rows : List Row} {f : Custody.State} {d : Layout} {p : Slots} {b : Book}
    {entries : List Raw} {used : List Key}

open SweepWindow CollectAllocate CollectDebit WideMemory CollectTable
open SweepState
variable (cfg : Fixed d p b f total) (live : Live d p b f total s st i prior (x::xs))
include cfg live

theorem link :
    b.dir b.c.domainId x.market = some (b.keys i) ∧
    CollectShardCheck.Links s b.ctx (slot b.p i) b.e b.c.domain.key x.market := by
  have bound := live.count
  rw [List.length_cons] at bound
  have lt : i < positions b := by omega
  have cap := cfg.limit
  have hi := live.margin.fits
  rw [live.len] at hi
  obtain ⟨mid,stage,_⟩ := live.links 0 x rfl
  rw [Nat.add_zero] at mid stage
  have off : (slot b.p i).toNat = b.p.toNat+(154+96*i) := u64_add_ofNat_toNat_noWrap (by omega)
  have low := cfg.low
  exact ⟨by rw [mid];exact cfg.directory i lt,by rw [live.pointers.program];exact live.program,
    by rw [live.pointers.domain];exact live.domain,
    (CollectDirectory.index live.margin live.len (by omega)).trans stage.symm,by omega,by omega⟩

theorem quote (pos : 0 < due x) :
    CollectQuote.Inputs s b.ctx (cell b i) (lp p) total prior (due x).toNat f := by
  have eq := live.tally
  rw [debtStep] at eq
  have small := (Custody.backed_iff _).mp cfg.backed
  simp only [Rivalt.Cash.ready,Custody.project,Rivalt.Cash.cap,Rivalt.Pilot.cap] at small
  have cash := cfg.funded
  have budget : Budget total prior (due x).toNat := ⟨by omega,by omega⟩
  have fit := budget.limits.1
  have data := live.cells 0 x rfl
  rw [Nat.add_zero] at data
  exact ⟨data.debt.trans (by unfold WideDivide.pack;omega),live.sum,live.paid,live.allocated,
    cfg.backed,cash,budget,by omega⟩

theorem inputs (svc : 0 < due x → CollectShard.Derived s b.ctx (slot b.p i) (b.keys i).settlement) :
    CollectPair.Inputs s b.ctx b.p (cell b i) (lp p) b.e b.c st (b.keys i) i x total prior f := by
  have bound := live.count
  have space := live.space
  rw [List.length_cons] at bound space
  have lt : i < positions b := by omega
  have cap := cfg.limit
  have top := cfg.ceiling
  have low := cfg.low
  have depth := live.level
  obtain ⟨_,gap,room⟩ := address cfg lt
  have len := live.len
  have data := live.cells 0 x rfl
  rw [Nat.add_zero] at data
  by_cases flat : due x = 0
  · exact .inl ⟨flat,data,live.margin,by omega,by omega⟩
  have pos : 0 < due x := by have nn : 0 ≤ due x := Int.le_max_left _ _;omega
  obtain ⟨_,mid,leg⟩ := live.links 0 x rfl
  rw [Nat.add_zero] at mid leg
  apply SweepSelected.charged live.window cfg.sizes (cfg.width i lt) cfg.base (by omega)
    cfg.cap cfg.distinct (link cfg live).2 (svc pos) mid leg
  have safe := cfg.order.headers p.m (by simp)
  have off : (AccountView.keyPtr p.m).toNat = p.m.toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by have := safe.fits;omega)
  have ma : b.p.toNat = p.m.toNat+88 := by
    rw [cfg.ptr]
    exact u64_add_ofNat_toNat_noWrap (k := 88) (by have := safe.fits;omega)
  have ge : 0x400000000 ≤ (AccountView.keyPtr p.m).toNat := live.owner.above
  refine ⟨depth,gap,⟨live.margin,by omega,by rw [len];exact cfg.sep⟩,?_,?_,?_,by omega,
    data,quote cfg live pos,by omega⟩
  · rw [live.pointers.margin]
    exact ⟨⟨live.owner.bytes.fits,live.owner.bytes.data⟩,by omega⟩
  · rw [live.pointers.margin];omega
  · rw [live.pointers.margin];omega

end Program.SweepRow
