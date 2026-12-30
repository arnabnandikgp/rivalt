import CollectPrepare

namespace Program.CollectPortfolioEnd
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView CollectBits CollectWitness
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd CollectPayPaid CashAccountsRead CashEntry CollectPrepare

/-! Agreement at the occupied portfolio boundary, before moving
the withdrawal through the cash, token and counter routines. -/
def RowsReady (s : SvmState) (p : Slots) (b : Book) (q : Input) :=
  ∀ t u rows a payments, Before s t u p b q.amount rows a payments →
    CollectSweep.Ready b.ctx b.p (AccountView.dataPtr p.l) b.e b.dir b.c q.balances.funds
      (debt rows).toNat u (CollectPayEnd.start b) (b.ctx+160) 0 0 rows

variable {b : Book} {s t u : SvmState} {rows : List Row} {p : Slots} {count : Ptr}
    {q : Input} {balances : Balances} {a : Int} {payments : List Collection} {out : Cross.Stage}

theorem plan (occ : Occupied s p b count) (ready : RowsReady s p b q)
    (pre : Before s t u p b q.amount rows a payments) :
    Plan b t u (AccountView.dataPtr p.l) q.amount rows a payments q.balances.funds := by
  have maps := ready _ _ _ _ _ pre
  obtain ⟨start,_,ok,mem⟩ := pre
  have data := occ.inputs
  have room := data.space
  have bound := data.low
  have lev := start.frame.level
  have pos : b.ctx.toNat+1440 = s.stackSp.toNat := by
    rw [data.ctx];exact CollectAllocate.position (by omega)
  refine ⟨?_,ok,mem,maps⟩
  unfold positions
  exact ⟨start.site,start.empty.sums,data.cap,by omega,by omega,occ.maps t start⟩

theorem agrees (occ : Occupied s p b count) (h : Ordinary b q) (ready : RowsReady s p b q) :
    (∃ y, CashRoute.portfolio p q.amount count s = .ok () y) ↔
      ∃ balances out, prepare b q = some (balances,out) := by
  constructor
  · rintro ⟨y,run⟩
    obtain ⟨rs,v,cs,t,u,pre,op⟩ := CollectBefore.committed occ run
    obtain ⟨out,done⟩ := (decision (plan occ ready pre)).mp ⟨_,op⟩
    obtain ⟨bal,collect⟩ := CollectPrepare.collect h pre.2.2.1
    exact ⟨bal,out,(equivalent occ h).mpr ⟨pre.2.1,rs,v,cs,pre.2.2.1,collect,done⟩⟩
  · rintro ⟨bal,stage,result⟩
    obtain ⟨mode,rs,v,cs,ok,_,done⟩ := (equivalent occ h).mp result
    apply CollectBefore.complete occ mode ok
    intro t u pre
    exact (decision (plan occ ready pre)).mpr ⟨stage,done⟩

theorem receipt {y : SvmState} (occ : Occupied s p b count) (h : Ordinary b q)
    (ready : RowsReady s p b q) (op : CashRoute.portfolio p q.amount count s = .ok () y)
    (ok : prepare b q = some (balances,out)) :
    BytesAt y b.p (write64 out.margin.data 83 balances.funds.cash) ∧
    traceOf y = traceOf (OwnerTriple.logged s out.logs) ∧
    Cross.accountSet b.xs out.used = true := by
  obtain ⟨rs,v,cs,t,u,pre,run⟩ := CollectBefore.committed occ op
  have spec := plan occ ready pre
  obtain ⟨stage,admitted⟩ := (decision spec).mp ⟨_,run⟩
  obtain ⟨bal,collect⟩ := CollectPrepare.collect h spec.ok
  have host : prepare b q = some (bal,stage) :=
    (equivalent occ h).mpr ⟨pre.2.1,rs,v,cs,spec.ok,collect,admitted⟩
  rw [ok] at host
  cases host
  obtain ⟨yes,image,trace,_⟩ := CollectPayPaid.receipt spec run admitted.1
  have cash := (Cross.collection_exact collect).1
  have quiet := (CollectHandoff.fixed pre occ).2.2.2.2
  rw [← cash,Int.toNat_natCast,UInt64.ofNat_toNat] at image
  exact ⟨image,trace.trans (by
    simp only [traceOf,Prod.mk.injEq] at quiet
    simp only [OwnerTriple.logged,traceOf,Prod.mk.injEq]
    grind),yes⟩

end Program.CollectPortfolioEnd
