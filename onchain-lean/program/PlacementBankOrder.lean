import PlacementBankClock

namespace Program.PlacementBankOrder
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open MakerClock (ptr start stamp)
open PlacementBankInput (slots rows)
open PlacementRoute (headers commit)
variable {s t u : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {b : Bool}
open PlacementBankClock
open CollectSequence (bind refused)

/-- Branch point after fixed admission, destination ownership and clock. -/
def branch (p len : Ptr) (xs : List SerializedAccSpec) (packed : Bool) (clock : Ptr) : SolanaM Unit :=
  let x := slots p xs len
  let ix := OwnerPair.message p xs
  let first := accPtr p xs 10
  let count := UInt64.ofNat xs.length
  let pid := x.pid
  if packed then
    PlacementFlat.page true true ix len (AccountView.dataPtr x.order) (AccountView.keyPtr x.order)
      (AccountView.keyPtr x.ma) (AccountView.dataPtr x.sig) (AccountView.dataPtr x.market)
      (AccountView.keyPtr x.actor) (AccountView.dataPtr x.ma) (AccountView.dataPtr x.exec)
      (AccountView.dataPtr x.risk) (AccountView.dataPtr x.status) (AccountView.dataPtr x.layout) clock
      first (count-10) pid
  else
    PlacementFlat.portfolio x.dom first ix len (AccountView.dataPtr x.order) (AccountView.keyPtr x.order)
      (AccountView.keyPtr x.ma) (AccountView.dataPtr x.sig) (AccountView.dataPtr x.market)
      (AccountView.keyPtr x.actor) (AccountView.dataPtr x.ma) (AccountView.dataPtr x.exec)
      (AccountView.dataPtr x.risk) (AccountView.dataPtr x.status) clock (count-10) pid

theorem parts (p len : Ptr) (xs : List SerializedAccSpec) (b : Bool) :
    commit p len xs b = (do
      output p len xs b
      let clock ← stackAlloc 40
      Owner.check ((← getClock clock) == 0)
      branch p len xs b clock : SolanaM Unit) := rfl

variable (h : PlacementBankInput.Input s p xs len e) (fr : Frame s t 752)
include h fr

theorem enter (valid : PlacementOrderAccount.Valid (rows s p xs).order e.runtime.clearing b)
    (clock : Read s t e) :
    commit p len xs b t = branch p len xs b (ptr t) (stamp t) := by
  have dest := (order h fr).mpr ⟨valid,rfl⟩
  have alloc : stackAlloc 40 t = .ok (ptr t) (start t) := rfl
  have ok : Owner.check ((0:Ptr) == 0) (stamp t) = .ok () (stamp t) := rfl
  rw [parts,bind dest,bind alloc,bind clock.ok,bind ok]

theorem refuse (bad : ¬ PlacementOrderAccount.Valid (rows s p xs).order e.runtime.clearing b) :
    ∃ code u, commit p len xs b t = .err code u ∧ traceOf u = traceOf s := by
  cases out : output p len xs b t with
  | ok _ v => exact (bad ((order h fr).mp out).1).elim
  | err code v =>
    have quiet := PlacementOrderAccount.quiet (accPtr p xs 9) (OwnerPair.program p xs len) b t
    change observed (output p len xs b t) = traceOf t at quiet
    rw [out] at quiet
    rw [parts,refused out]
    exact ⟨code,v,rfl,Eq.trans quiet fr.trace⟩

theorem accepted (clock : Read s t e) :
    commit p len xs b t = .ok () u ↔
      PlacementOrderAccount.Valid (rows s p xs).order e.runtime.clearing b ∧
        branch p len xs b (ptr t) (stamp t) = .ok () u := by
  by_cases valid : PlacementOrderAccount.Valid (rows s p xs).order e.runtime.clearing b
  · rw [enter h fr valid clock,and_iff_right valid]
  · obtain ⟨_,_,fail,_⟩ := refuse h fr valid
    rw [fail]
    simp [valid]

end Program.PlacementBankOrder
