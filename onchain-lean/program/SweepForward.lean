import SweepRow

namespace Program.SweepForward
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

theorem advance
    (h : CollectPair.Inputs s b.ctx b.p (cell b i) (lp p) b.e b.c st (b.keys i) i x total prior f)
    (op : CollectPair.source s b.ctx b.p (cell b i) (lp p) i = .ok () t)
    (ok : host b.e b.c st (b.keys i) x total prior = some out) :
    Live d p b f total t (CollectSeries.project out i (paymentAt total prior x))
      (i+1) (prior+(due x).toNat) xs := by
  have bound := live.count
  have space := live.space
  rw [List.length_cons] at bound space
  have lt : i < positions b := by omega
  have cap := cfg.limit
  obtain ⟨here,gap,room⟩ := address cfg lt
  obtain ⟨window,fr⟩ := SweepWindow.advance live.window cfg.base cfg.low cfg.sep cfg.ptr room gap
    live.len (SweepRow.link cfg live).1 h op ok
  obtain ⟨keep,paid⟩ := SweepScratch.carry cfg.low room gap live.paid h op ok
  have limit : (lp p).toNat+76 ≤ 2^64 :=
    Nat.le_trans cfg.order.lv (Nat.le_of_lt (AccountView.dataPtr p.v).toNat_lt)
  have alloc := (CollectLedgerFrame.single h (by rw [live.len];exact cfg.sep) limit live.allocated op ok).1
  obtain ⟨ptr,sum⟩ := SweepKeep.header keep gap room live.pointers live.sum
  have above := keep.below
  have depth := keep.cost
  have lo := live.level
  have current := live.tally
  rw [debtStep] at current
  have move : CollectPoolSweep.Frame d (input s) (input t) (mp p) (lp p) := fun j hj => fr j hj
  have key (z : Ptr) (hz : z ∈ [p.o,p.d,p.m,p.l,p.mint,p.auth,p.v,p.w,p.tok]) :
      Safe d p (AccountView.keyPtr z) 32 :=
    (cfg.order.headers _ hz).offset 8 32 (by decide) (by decide)
  refine ⟨window,by omega,by omega,ptr,WithdrawBuffers.stored move (Nat.le_refl _) cfg.order.program live.program,
    WithdrawBuffers.stored move (Nat.le_refl _) (key _ (by simp)) live.domain,
    WithdrawBuffers.stored move (Nat.le_refl _) (key _ (by simp)) live.owner,
    ?_,?_,paid,alloc,sum,by omega,by omega,?_,?_⟩
  · simp only [CollectSeries.project,CollectSweep.unchanged ok]
    exact (CollectPair.receipt h op ok).2
  · simp only [CollectSeries.project,CollectSweep.unchanged ok]
    exact (SweepLater.updated live.len (by omega) _).1
  · intro j y hy
    have next := live.cells (j+1) y hy
    rw [show i+(j+1) = i+1+j by omega] at next
    have jlt := (List.getElem?_eq_some_iff.mp hy).choose
    obtain ⟨pos,_,endAt⟩ := address cfg (i := i+1+j) (by omega)
    exact SweepKeep.later keep gap next (by omega) (by omega)
  · intro j y hy
    have next := live.links (j+1) y hy
    rw [show i+(j+1) = i+1+j by omega] at next
    simp only [CollectSeries.project,CollectSweep.unchanged ok]
    obtain ⟨mid,leg⟩ := SweepLater.later live.len (i := i) (j := i+1+j) (by omega)
      (paymentAt total prior x).position (by omega)
    exact ⟨next.1,next.2.1.trans mid.symm,next.2.2.trans leg.symm⟩

end Program.SweepForward
