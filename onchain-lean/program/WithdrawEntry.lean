import WithdrawOutput

namespace Program.WithdrawEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents
open CashAccountsRead CashEntry CashDecoded CashPlan CashRoute CashReturn CashEffects
open CollectRows CollectBefore CollectPortfolioEnd CollectFundsEnd CollectPoolLocator
open WithdrawBuffers

/-! Occupied cross withdrawals on the ordinary backed cash profile.
The row prerequisites remain explicit. Runtime answers concern only
the actual signed token call after successful collection. -/
structure Linked (d : Layout) (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec)
    (p : Slots) (b : Book) (src : Rows) (ix : Bytes) : Prop where
  serialized : ValidSerializedInput s i xs 16
  count : xs.length = 9+b.xs.length
  max : b.xs.length ≤ 64
  atSlots : slots i xs = p
  req : CashDecoded.request ix true
  bytes : BytesAt s (OwnerPair.message i xs) ix
  im : Images s p b.e.runtime src
  addr : Responses s p b.e.runtime src
  ordinary : CashProjection.Ordinary src
  ord : WithdrawBuffers.Order d p
  room : 424 ≤ s.stackSp.toNat
  low : s.stackSp.toNat ≤ 0x400000000
  margin : b.m = src.m
  terms : b.c = context src
  occupied : ¬ Clear src.m
  backed : Custody.backed (balances src).funds = true
  inputs : ∀ t, inspect p s = .ok () t →
    Occupied t p b (UInt64.ofNat xs.length) ∧ CollectPoolSweep.Buffers d t p b ∧
      RowsReady t p b (input src ix true)
  runtime : ∀ t u bal out, inspect p s = .ok () t →
    portfolio p (amount ix) (UInt64.ofNat xs.length) t = .ok () u →
    CollectPrepare.prepare b (input src ix true) = some (bal,out) →
    CashPay.Space u p ∧ CashPayout.ResponseAt u u p (staged src out bal) (amount ix)

variable {d : Layout} {s t u z : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {p : Slots}
    {b : Book} {src : Rows} {ix : Bytes} {bal endBal : Balances} {out : Cross.Stage}
    (h : Linked d s i xs p b src ix)

include h in
theorem route (z : SvmState) :
    Cash.entry i s = .ok () z ↔
      ∃ t u, inspect p s = .ok () t ∧
      portfolio p (amount ix) (UInt64.ofNat xs.length) t = .ok () u ∧
      scalar p (amount ix) true u = .ok () z := by
  have cap := h.max
  rw [CashRoute.route h.serialized (by rw [h.count];omega) h.req h.bytes,h.atSlots]
  simp only [CashRoute.execute,ite_true,bind_ok_iff,OwnerContext.one]
  grind

include h in
theorem admitted (pre : inspect p s = .ok () t) :
    Records src ∧ CashAccounts.authorized b.e.runtime (context src) ∧
    CollectPrepare.Ordinary b (input src ix true) := by
  have ok := (CashAdmission.checked h.im h.addr h.room).iff.mp ⟨_,pre⟩
  obtain ⟨record,check⟩ := (CashProjection.allowed _ h.ordinary).mp ok
  exact ⟨record,(CashAccounts.check_iff _ _).mp check,h.terms.symm,by rw [h.terms];exact check,
    rfl,by rw [h.margin];rfl,h.backed⟩

include h in
theorem collected (pre : inspect p s = .ok () t) :
    (∃ u, portfolio p (amount ix) (UInt64.ofNat xs.length) t = .ok () u) ↔
      ∃ bal out, CollectPrepare.prepare b (input src ix true) = some (bal,out) := by
  obtain ⟨occ,_,ready⟩ := h.inputs t pre
  have eq := CollectPortfolioEnd.agrees occ (admitted h pre).2.2 ready
  rw [show (input src ix true).amount = amount ix by rfl] at eq
  exact eq

include h in
theorem payment (pre : inspect p s = .ok () t)
    (op : portfolio p (amount ix) (UInt64.ofNat xs.length) t = .ok () u)
    (ok : CollectPrepare.prepare b (input src ix true) = some (bal,out)) :
    FundSpec.Spec u (scalar p (amount ix) true)
      (∃ endBal, CashEntry.effects bal endBal (amount ix) true)
      (fun z => ∃ endBal, CashEntry.effects bal endBal (amount ix) true ∧
        WithdrawOutput.Effect d s z p src out (amount ix) endBal) := by
  obtain ⟨occ,buffers,ready⟩ := h.inputs t pre
  obtain ⟨space,bank⟩ := h.runtime t u bal out pre op ok
  have top := Nat.le_trans space.below (by decide : STACK_MEM_HI.toNat ≤ 0x400000000)
  obtain ⟨_,auth,ordinary⟩ := admitted h pre
  have check := CashAdmission.checked h.im h.addr h.room
  have tokens := (check.iff.mp ⟨_,pre⟩).2.2.2.2.2.2.1
  have st := WithdrawHandoff.state h.im h.ord (check.frame t pre) h.low h.margin
    occ buffers ordinary ready op ok top
  have spec := WithdrawHandoff.scalarSpec (ix := ix) st h.ord auth tokens space bank
  refine ⟨spec.complete,?_⟩
  intro z last
  obtain ⟨yes,endBal,done,effect⟩ := spec.committed last
  exact ⟨yes,endBal,done,WithdrawOutput.effect st h.ord h.im.ls top effect⟩

include h in
theorem committed (ok : Cash.entry i s = .ok () z) :
    ∃ bal out endBal, WithdrawHost.Valid src b ix bal out endBal ∧
      WithdrawOutput.Effect d s z p src out (amount ix) endBal := by
  obtain ⟨t,u,pre,op,last⟩ := (route h z).mp ok
  obtain ⟨rec,auth,_⟩ := admitted h pre
  obtain ⟨bal,out,prep⟩ := (collected h pre).mp ⟨_,op⟩
  obtain ⟨endBal,done,effect⟩ := ((payment h pre op prep).committed last).2
  exact ⟨bal,out,endBal,⟨rec,prep,auth,done⟩,effect⟩

include h in
theorem complete (ok : WithdrawHost.Valid src b ix bal out endBal) :
    ∃ z, Cash.entry i s = .ok () z ∧ WithdrawOutput.Effect d s z p src out (amount ix) endBal := by
  obtain ⟨rec,prep,auth,done⟩ := ok
  have admission := CashProjection.admission h.im h.addr h.room h.ordinary
  obtain ⟨t,pre⟩ := admission.iff.mpr ⟨rec,auth⟩
  obtain ⟨u,op⟩ := (collected h pre).mpr ⟨_,_,prep⟩
  have spec := payment h pre op prep
  obtain ⟨z,last⟩ := spec.complete ⟨_,done⟩
  obtain ⟨result,other,effect⟩ := (spec.committed last).2
  have eq : result = endBal := by
    have one := (WithdrawHost.outcome (slot := s.slot) (z := s.slot)).mpr ⟨auth,other,rfl⟩
    have two := (WithdrawHost.outcome (slot := s.slot) (z := s.slot)).mpr ⟨auth,done,rfl⟩
    exact (Prod.mk.inj (Option.some.inj (one.symm.trans two))).1
  exact ⟨z,(route h z).mpr ⟨t,u,pre,op,last⟩,eq ▸ effect⟩

include h in
theorem accepted :
    (∃ z, Cash.entry i s = .ok () z) ↔ (WithdrawHost.report src b ix s.slot).events ≠ [] := by
  constructor
  · rintro ⟨_,op⟩
    obtain ⟨_,_,_,ok,_⟩ := committed h op
    rw [WithdrawHost.output h.req h.occupied h.margin ok]
    simp [WithdrawHost.success]
  · intro ev
    obtain ⟨bal,out,endBal,valid⟩ := WithdrawHost.accepted h.req h.occupied h.margin ev
    obtain ⟨z,op,_⟩ := complete h valid
    exact ⟨z,op⟩

def Receipt (d : Layout) (s : SvmState) (p : Slots) (b : Book) (src : Rows)
    (ix : Bytes) (op : SvmStep Unit) :=
  let report := WithdrawHost.report src b ix s.slot
  match op with
  | .err _ _ => report.events = [] ∧ report.post = rows src ++ b.xs ∧ OwnerReceipt.visible s op = s
  | .ok _ z => ∃ bal out endBal, WithdrawHost.Valid src b ix bal out endBal ∧
      report = WithdrawHost.success src out (amount ix) s.slot endBal ∧
      WithdrawOutput.Effect d s z p src out (amount ix) endBal

include h in
theorem receipt : Receipt d s p b src ix (Cash.entry i s) := by
  cases op : Cash.entry i s with
  | ok _ z =>
    obtain ⟨bal,out,endBal,valid,effect⟩ := committed h op
    exact ⟨bal,out,endBal,valid,WithdrawHost.output h.req h.occupied h.margin valid _,effect⟩
  | err code u =>
    have none : (WithdrawHost.report src b ix s.slot).events = [] := by
      apply Classical.byContradiction
      intro visible
      obtain ⟨_,done⟩ := (accepted h).mpr visible
      rw [op] at done
      contradiction
    exact ⟨none,Cross.noPartialCommit _ _ _ _ _ _ none,rfl⟩

/-- Only the requested amount leaves the vault. The rounded portfolio
charge moves from active to settlement and leaves fees untouched. -/
structure Accounting (before after : Balances) (held n : Ptr) (debit : Int) : Prop where
  charge : 0 ≤ debit
  cash : (after.funds.cash.toNat : Int) + n.toNat + debit = before.funds.cash.toNat
  reserved : held.toNat ≤ after.funds.cash.toNat
  active : (after.funds.active.toNat : Int) + n.toNat + debit = before.funds.active.toNat
  settlement : (after.funds.settlement.toNat : Int) = before.funds.settlement.toNat + debit
  fees : after.funds.fees = before.funds.fees
  wallet : after.wallet.toNat = before.wallet.toNat + n.toNat
  vault : after.funds.vault.toNat + n.toNat = before.funds.vault.toNat
  ledger : after.ledgerSeq.toNat = before.ledgerSeq.toNat+1
  margin : after.marginSeq.toNat = before.marginSeq.toNat+1
  backed : Custody.backed after.funds = true

theorem accounting (ok : WithdrawHost.Valid src b ix bal out endBal) :
    ∃ rs, (List.range (Wire.read b.m.data 150 4)).mapM
      (Cross.inputs b.e.runtime b.dir b.e.clock (context src) b.m b.xs) = some rs ∧
      Accounting (balances src) endBal (word b.m 91) (amount ix)
        (Rivalt.Cash.atoms (Portfolio.debt rs)) := by
  obtain ⟨_,prepare,_,move⟩ := ok
  obtain ⟨_,_,_,rs,parsed,_,_,room,_,charged⟩ := Cross.prepared prepare
  have stage : ∃ x, Cross.collect (balances src) x = some bal := by
    simp [CollectPrepare.prepare,Cross.prepare,Option.bind_eq_some_iff,guard,Prod.exists] at prepare
    obtain ⟨_,_,_,a,_,_,_,collect,_,_,_,_,rfl,rfl⟩ := prepare
    exact ⟨a,collect⟩
  obtain ⟨x,collect⟩ := stage
  obtain ⟨_,fee,wallet,vault,fixed,other,backed⟩ := Cross.collection_exact collect
  obtain ⟨one,two⟩ := CollectFundsEnd.sequences collect
  obtain ⟨_,cash,_,_,last⟩ := CashEntry.conserved move
  obtain ⟨m,fees,pool,_,w,v,ls,ms⟩ := move
  obtain ⟨_,active,_,_,_⟩ := Rivalt.Cash.externalCash m
  have before := (Custody.backed_iff _).mp ((by
    simp [Cross.collect,guard,Option.bind_eq_some_iff] at collect
    exact collect.1.1 : Custody.backed (balances src).funds = true))
  have post := (Custody.backed_iff _).mp backed
  have nonneg := Portfolio.nonnegative rs
  have charge := (CollectCeiling.whole (Portfolio.debt rs).toNat).1
  rw [Int.toNat_of_nonneg nonneg] at charge
  simp only [Custody.delta,ite_true] at w v
  simp only [Custody.project,Rivalt.Cash.ready] at before post active
  simp only [input] at charged room
  refine ⟨rs,parsed,?_,?_,?_,?_,?_,fees.trans fee,?_,?_,?_,?_,last⟩
  · omega
  · omega
  · omega
  · omega
  · rw [pool];omega
  · rw [← wallet];omega
  · rw [← vault];omega
  · rw [← one];exact ls
  · rw [← two];exact ms

include h in
theorem conserved (op : Cash.entry i s = .ok () z) :
    ∃ bal out endBal rs, WithdrawHost.Valid src b ix bal out endBal ∧
      WithdrawOutput.Effect d s z p src out (amount ix) endBal ∧
      (List.range (Wire.read b.m.data 150 4)).mapM
        (Cross.inputs b.e.runtime b.dir b.e.clock (context src) b.m b.xs) = some rs ∧
      Accounting (balances src) endBal (word b.m 91) (amount ix)
        (Rivalt.Cash.atoms (Portfolio.debt rs)) := by
  obtain ⟨bal,out,endBal,valid,effect⟩ := committed h op
  obtain ⟨rs,parsed,post⟩ := accounting valid
  exact ⟨bal,out,endBal,rs,valid,effect,parsed,post⟩

end Program.WithdrawEntry
