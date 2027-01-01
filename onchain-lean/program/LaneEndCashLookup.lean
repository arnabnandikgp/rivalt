import LaneEndLedgerView

namespace Program.LaneEndCashLookup
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts LaneEndResidual GovernInput
open BankTable (descriptor record)
variable {p len q n seen fault : Ptr} {xs : List SerializedAccSpec} {i used num : Nat}
    (h : BankObserved.Input s p xs len) (frame : Frame s t used)
open AccountView (dataPtr)
open LaneEndWitnessHeader
open LaneEndLookup (tail)
variable {m pid : Ptr} {e : FirmRule.Env} {row domain : Raw}
    {find : List Bytes → Option Key} {j : Nat} {id : Key}

open LaneEndLedgerView

def Admitted (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (n m pid : Ptr) (row : Raw) :=
  ∃ j u, 5 < j ∧ j < xs.length ∧ record s p xs j = row ∧
    run p xs n m pid t = .ok (dataPtr (accPtr p xs j)) u ∧ Frame t u 96

def Denied (t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (n m pid : Ptr) :=
  ∃ c u, run p xs n m pid t = .err c u ∧ traceOf u = traceOf t ∧
    OwnerReceipt.visible t (.err c u) = t

variable (ctx : Context s t p len n m pid xs used ma e find)
include ctx

theorem lookup :
    match request e find ma (tail s p xs) with
    | some a => Admitted s t p xs n m pid a
    | none => Denied t p xs n m pid := by
  have dom := domainStep ctx
  unfold request
  cases a : cfg e ma (tail s p xs) with
  | none =>
    rw [a] at dom
    obtain ⟨c,no⟩ := dom
    exact ⟨c,t,by rw [sequence,LaneEndCounter.fail no],rfl,rfl⟩
  | some d =>
    rw [a] at dom
    obtain ⟨j,_,_,rfl,step,context⟩ := dom
    have result := LaneEndDomain.result context
    simp only [Option.bind_eq_bind,Option.bind_some]
    cases req : LaneEndDomain.request find (record s p xs j) with
    | none =>
      rw [req,LaneEndDomain.Result] at result
      obtain ⟨c,u,no,tr⟩ := result
      exact ⟨c,u,by rw [sequence,MakerClock.bind step,LaneEndCounter.fail no],tr,rfl⟩
    | some k =>
      rw [req,LaneEndDomain.Result] at result
      obtain ⟨u,addr,fr,key⟩ := result
      have ledger := cashStep ctx fr key
      simp only [Option.bind_some]
      cases row : cash e ma (tail s p xs) k with
      | none =>
        rw [row] at ledger
        obtain ⟨c,no⟩ := ledger
        exact ⟨c,u,by rw [sequence,MakerClock.bind step,MakerClock.bind addr,no],fr.trace,rfl⟩
      | some x =>
        rw [row] at ledger
        obtain ⟨i,lo,hi,read,op⟩ := ledger
        exact ⟨i,u,lo,hi,read,by rw [sequence,MakerClock.bind step,MakerClock.bind addr,op],fr⟩

theorem selected (yes : request e find ma (tail s p xs) = some row) :
    ∃ j u, 5 < j ∧ j < xs.length ∧ record s p xs j = row ∧
      run p xs n m pid t = .ok (dataPtr (accPtr p xs j)) u ∧ Frame t u 96 ∧
      inputAddr (dataPtr (accPtr p xs j)) 76 u = .ok (dataPtr (accPtr p xs j)) u ∧
      LaneEndFrame.At u (dataPtr (accPtr p xs j)) 76 row := by
  have result := lookup ctx
  rw [yes] at result
  obtain ⟨j,u,lo,hi,rfl,op,fr⟩ := result
  have info : (record s p xs j).data.length = 76 := by
    simp [request,cash,LaneEndCashRow.valid,FirmWriteRule.record,guard,Option.bind_eq_some_iff] at yes
    grind
  have size := info
  rw [BankTable.size] at size
  have slot := BankLayout.slot ctx.input.wire (BankTable.member hi) (ctx.fresh _ hi)
  have bound := slot.2.2.2.2
  have off : (dataPtr (accPtr p xs j)).toNat = (accPtr p xs j).toNat+88 :=
    u64_add_ofNat_toNat_noWrap (k:=88) (by omega)
  have image := account ctx.input (GovernInput.compose ctx.setup fr) hi (ctx.fresh _ hi)
  refine ⟨j,u,lo,hi,rfl,op,fr,?_,image.image.bytes,info⟩
  exact inputAddr_ok (BankSlot.setup ctx.input.wire ctx.input.low (BankTable.member hi) (ctx.fresh _ hi)).1.high (by rw [off,show (76:Ptr).toNat = 76 by rfl];omega) u

theorem accepted :
    (request e find ma (tail s p xs)).isSome = true ↔ ∃ a u, run p xs n m pid t = .ok a u := by
  have result := lookup ctx
  cases choice : request e find ma (tail s p xs) with
  | some row =>
    rw [choice] at result
    obtain ⟨_,_,_,_,_,run,_⟩ := result
    exact ⟨fun _ => ⟨_,_,run⟩,fun _ => rfl⟩
  | none =>
    rw [choice] at result
    obtain ⟨_,_,no,_⟩ := result
    simp [no]

theorem refused :
    request e find ma (tail s p xs) = none ↔ Denied t p xs n m pid := by
  have result := lookup ctx
  cases choice : request e find ma (tail s p xs) with
  | none =>
    rw [choice] at result
    exact ⟨fun _ => result,fun _ => rfl⟩
  | some row =>
    rw [choice] at result
    obtain ⟨_,_,_,_,_,op,_⟩ := result
    simp [Denied,op]

end Program.LaneEndCashLookup
