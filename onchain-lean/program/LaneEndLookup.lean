import LaneEndReads

namespace Program.LaneEndLookup
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts LaneEndResidual GovernInput
open BankTable (descriptor record)
variable {p len q n seen fault : Ptr} {xs : List SerializedAccSpec} {i used num : Nat}
    (h : BankObserved.Input s p xs len) (frame : Frame s t used)
open AccountView (dataPtr keyPtr)
open LaneEndOwnerRow LaneEndWitnessHeader
variable {m pid : Ptr} {e : FirmRule.Env} {row : Raw}
    {find : List Bytes → Option Key}

def request (e : FirmRule.Env) (find : List Bytes → Option Key) (ma : Raw)
    (rows : List Raw) : Option Raw := do
  let id ← find (LaneEndWitness.residualSeeds ma)
  let row ← RiskWire.lookup rows id
  guard (valid e ma row)
  return row

def tail (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  (BankTable.records s p xs).drop 6

def run (p : Ptr) (xs : List SerializedAccSpec) (n m pid : Ptr) :=
  residual (accPtr p xs 5) n m pid

structure Context (s t : SvmState) (p len n m pid : Ptr) (xs : List SerializedAccSpec)
    (used : Nat) (ma : Raw) (e : FirmRule.Env) (find : List Bytes → Option Key) : Prop where
  input : BankObserved.Input s p xs len
  setup : Frame s t used
  fresh : BankOriginal.Unique xs
  size : 6+n.toNat = xs.length
  ms : ma.data.length = 1698
  margin : BytesAt t m ma.data
  above : t.stackSp.toNat ≤ m.toNat
  program : Address.Stored t pid e.clearing
  room : 128 ≤ t.stackSp.toNat
  service : LaneEndFind.answer (t.stackSp-128+88) (LaneEndFind.search t m pid) =
    find (LaneEndWitness.residualSeeds ma)

def Admitted (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (n m pid : Ptr) (row : Raw) :=
  ∃ j u, 5 < j ∧ j < xs.length ∧ record s p xs j = row ∧
    run p xs n m pid t = .ok (dataPtr (accPtr p xs j)) u ∧ Frame t u 128

def Denied (t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (n m pid : Ptr) :=
  ∃ c u, run p xs n m pid t = .err c u ∧ traceOf u = traceOf t ∧
    OwnerReceipt.visible t (.err c u) = t

variable (ctx : Context s t p len n m pid xs used ma e find)
include ctx

theorem lookup :
    match request e find ma (tail s p xs) with
    | some a => Admitted s t p xs n m pid a
    | none => Denied t p xs n m pid := by
  unfold request
  cases call : find (LaneEndWitness.residualSeeds ma) with
  | none =>
    obtain ⟨c,u,err,quiet⟩ := LaneEndFind.denied (ctx.service.trans call)
    change Denied _ _ _ _ _ _
    exact ⟨c,u,by rw [run,parts,LaneEndCounter.fail err],quiet,rfl⟩
  | some id =>
    obtain ⟨u,op,fr,key⟩ := LaneEndFind.accepted ctx.room (ctx.service.trans call)
    have full := GovernInput.compose ctx.setup fr
    have picked := LaneEndCursor.search ctx.input full ctx.fresh key (i:=5) ctx.size rfl 6002
    simp only [Option.bind_some,Option.pure_def,Option.bind_eq_bind]
    cases rowEq : RiskWire.lookup (tail s p xs) id with
    | none =>
      unfold tail at rowEq
      rw [rowEq,LaneEndCursor.Match] at picked
      change Denied _ _ _ _ _ _
      exact ⟨6002,u,by rw [run,parts,MakerClock.bind op,LaneEndCounter.fail picked],fr.trace,rfl⟩
    | some a =>
      simp only [Option.bind_some,guard]
      unfold tail at rowEq
      rw [rowEq,LaneEndCursor.Match] at picked
      obtain ⟨j,lo,hi,rfl,yes⟩ := picked
      have im := LaneEndWitnessHeader.account ctx.input full hi (ctx.fresh _ hi)
      have base := OwnerScratch.keepInput ctx.margin ctx.above (GovernInput.below fr)
      have program := GovernInput.keyAfter ctx.program fr
      cases guardOk : valid e ma (record s p xs j) with
      | false =>
        obtain ⟨c,no⟩ := LaneEndReads.refused base ctx.ms im program guardOk
        change Denied _ _ _ _ _ _
        exact ⟨c,u,by rw [run,parts,MakerClock.bind op,MakerClock.bind yes,no],fr.trace,rfl⟩
      | true =>
        change Admitted _ _ _ _ _ _ _ _
        refine ⟨j,u,lo,hi,rfl,?_,fr⟩
        rw [run,parts,MakerClock.bind op,MakerClock.bind yes]
        exact (loaded base ctx.ms im program).mpr ⟨guardOk,rfl,rfl⟩

theorem selected (yes : request e find ma (tail s p xs) = some row) :
    ∃ j u, 5 < j ∧ j < xs.length ∧ record s p xs j = row ∧
      run p xs n m pid t = .ok (dataPtr (accPtr p xs j)) u ∧ Frame t u 128 ∧
      inputAddr (dataPtr (accPtr p xs j)) 100 u = .ok (dataPtr (accPtr p xs j)) u ∧
      LaneEndFrame.At u (dataPtr (accPtr p xs j)) 100 row := by
  have result := lookup ctx
  rw [yes] at result
  obtain ⟨j,u,lo,hi,rfl,op,fr⟩ := result
  have info : (record s p xs j).data.length = 100 := by
    simp [request,valid,FirmWriteRule.record,guard,Option.bind_eq_some_iff] at yes
    grind
  have size := info
  rw [BankTable.size] at size
  have slot := BankLayout.slot ctx.input.wire (BankTable.member hi) (ctx.fresh _ hi)
  have bound := slot.2.2.2.2
  have off : (dataPtr (accPtr p xs j)).toNat = (accPtr p xs j).toNat+88 :=
    u64_add_ofNat_toNat_noWrap (k:=88) (by omega)
  have image := account ctx.input (GovernInput.compose ctx.setup fr) hi (ctx.fresh _ hi)
  refine ⟨j,u,lo,hi,rfl,op,fr,?_,image.image.bytes,info⟩
  exact inputAddr_ok (BankSlot.setup ctx.input.wire ctx.input.low (BankTable.member hi) (ctx.fresh _ hi)).1.high (by rw [off,show (100:Ptr).toNat = 100 by rfl];omega) u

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

end Program.LaneEndLookup
