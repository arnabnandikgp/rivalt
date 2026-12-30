import LaneEndCashRow

namespace Program.LaneEndLedgerView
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

def cfg (e : FirmRule.Env) (ma : Raw) (rows : List Raw) : Option Raw := do
  let dom ← RiskWire.lookup rows (key ma 10)
  guard (!dom.executable && FirmWriteRule.record e dom 82 domainTag)
  return dom

def cash (e : FirmRule.Env) (ma : Raw) (rows : List Raw) (id : Key) : Option Raw := do
  let x ← RiskWire.lookup rows id
  guard (LaneEndCashRow.valid e ma x)
  return x

def request (e : FirmRule.Env) (find : List Bytes → Option Key) (ma : Raw)
    (rows : List Raw) : Option Raw := do
  let dom ← cfg e ma rows
  let id ← LaneEndDomain.request find dom
  cash e ma rows id

def first (p : Ptr) (xs : List SerializedAccSpec) (n m pid : Ptr) : SolanaM Ptr := do
  let dom ← seek (accPtr p xs 5) (m+10) n 6002
  LaneEndResidual.read dom pid 82 0x1b7329923fe7bfa7

def last (p : Ptr) (xs : List SerializedAccSpec) (n m pid q : Ptr) : SolanaM Ptr := do
  let a ← seek (accPtr p xs 5) q n 6013
  LaneEndCashRow.load m a pid

def run (p : Ptr) (xs : List SerializedAccSpec) (n m pid : Ptr) :=
  ledger (accPtr p xs 5) n m pid

theorem sequence (p : Ptr) (xs : List SerializedAccSpec) (n m pid : Ptr) :
    run p xs n m pid = (do
      let d ← first p xs n m pid
      let a ← LaneEndDomain.derive m d pid
      last p xs n m pid a) := by
  simp only [run,LaneEndCashRow.parts,first,last,GovernRole.assoc]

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
  room : 96 ≤ t.stackSp.toNat
  service : ∀ j, 5 < j → j < xs.length → cfg e ma (tail s p xs) = some (record s p xs j) →
    LaneEndDomain.Service t (dataPtr (accPtr p xs j)) pid (record s p xs j) find

variable (ctx : Context s t p len n m pid xs used ma e find)
include ctx

theorem domainStep :
    match cfg e ma (tail s p xs) with
    | none => ∃ c, first p xs n m pid t = .err c t
    | some d => ∃ j, 5 < j ∧ j < xs.length ∧ record s p xs j = d ∧
        first p xs n m pid t = .ok (dataPtr (accPtr p xs j)) t ∧
        LaneEndDomain.Context t m (dataPtr (accPtr p xs j)) pid d find := by
  have ms := ctx.ms
  have name := LaneEndMovementFields.identity (i:=10) (a:=ma) (m:=m)
    (s:=t) ⟨ctx.margin,ctx.above⟩ (by omega)
  have keyIm : AccountImage.KeyAt t (m+10) (key ma 10) := name.bytes.data
  have picked := LaneEndCursor.search ctx.input ctx.setup ctx.fresh keyIm (i:=5) ctx.size rfl 6002
  unfold cfg
  cases hit : RiskWire.lookup (tail s p xs) (key ma 10) with
  | none =>
    unfold tail at hit
    rw [hit,LaneEndCursor.Match] at picked
    exact ⟨6002,by rw [first,LaneEndCounter.fail picked]⟩
  | some d =>
    have selected : d.account.key = key ma 10 := by
      unfold RiskWire.lookup at hit
      have pick := List.find?_some hit
      exact beq_iff_eq.mp pick
    unfold tail at hit
    rw [hit,LaneEndCursor.Match] at picked
    obtain ⟨j,lo,hi,rfl,op⟩ := picked
    have im := account ctx.input ctx.setup hi (ctx.fresh _ hi)
    have test : (!((record s p xs j).executable) && FirmWriteRule.record e (record s p xs j) 82 domainTag) =
        true ↔ FirmPermitHeader.Valid (record s p xs j) e.clearing 82 0x1b7329923fe7bfa7 ∧
          (record s p xs j).executable = false := by
      simp only [Bool.and_eq_true,Bool.not_eq_true',FirmWriteRule.record,FirmPermitHeader.Valid,beq_iff_eq,
        and_assoc]
      rw [and_comm]
      simp only [and_assoc]
      rfl
    by_cases pass : FirmPermitHeader.Valid (record s p xs j) e.clearing 82 0x1b7329923fe7bfa7 ∧
        (record s p xs j).executable = false
    · have good := test.mpr pass
      have req : cfg e ma (tail s p xs) = some (record s p xs j) := by
        rw [cfg];unfold tail;rw [hit];simp only [Option.bind_eq_bind,Option.bind_some,good,guard,ite_true,Option.pure_def]
      simp only [Option.bind_eq_bind,Option.bind_some,good,guard,ite_true,Option.pure_def]
      refine ⟨j,lo,hi,rfl,?_,ctx.service j lo hi req,?_,im.image.bytes,im.image.above,pass.1.2.1,ctx.room⟩
      · rw [first,MakerClock.bind op]
        exact (header im ctx.program (by decide) _ _).mpr ⟨pass.1,pass.2,rfl,rfl⟩
      · rw [selected];exact name
    · have no := Bool.eq_false_iff.mpr (mt test.mp pass)
      simp only [Option.bind_eq_bind,Option.bind_some,no,guard]
      exact ⟨6004,by rw [first,MakerClock.bind op];exact denied im ctx.program (by decide) pass⟩

theorem cashStep (fr : Frame t u 96) (keyIm : AccountImage.KeyAt u q id) :
    match cash e ma (tail s p xs) id with
    | none => ∃ c, last p xs n m pid q u = .err c u
    | some x => ∃ j, 5 < j ∧ j < xs.length ∧ record s p xs j = x ∧
        last p xs n m pid q u = .ok (dataPtr (accPtr p xs j)) u := by
  have full := GovernInput.compose ctx.setup fr
  have picked := LaneEndCursor.search ctx.input full ctx.fresh keyIm (i:=5) ctx.size rfl 6013
  unfold cash
  cases hit : RiskWire.lookup (tail s p xs) id with
  | none =>
    unfold tail at hit
    rw [hit,LaneEndCursor.Match] at picked
    exact ⟨6013,by rw [last,LaneEndCounter.fail picked]⟩
  | some d =>
    unfold tail at hit
    rw [hit,LaneEndCursor.Match] at picked
    obtain ⟨j,lo,hi,rfl,op⟩ := picked
    have im := account ctx.input full hi (ctx.fresh _ hi)
    have base := OwnerScratch.keepInput ctx.margin ctx.above (below fr)
    have program := GovernInput.keyAfter ctx.program fr
    simp only [Option.bind_eq_bind,Option.bind_some,guard]
    cases guardOk : LaneEndCashRow.valid e ma (record s p xs j) with
    | false =>
      obtain ⟨c,no⟩ := LaneEndCashRow.refused base ctx.ms im program guardOk
      exact ⟨c,by rw [last,MakerClock.bind op,no]⟩
    | true =>
      refine ⟨j,lo,hi,rfl,?_⟩
      rw [last,MakerClock.bind op]
      exact (LaneEndCashRow.loaded base ctx.ms im program).mpr ⟨guardOk,rfl,rfl⟩

end Program.LaneEndLedgerView
