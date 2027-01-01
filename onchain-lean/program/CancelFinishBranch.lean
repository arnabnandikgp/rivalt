import CancelFinishInput

namespace Program.CancelFinishBranch
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows)
open MakerClock (ptr stamp)
open CollectRows (Book)
open CollectTable (input)
open CancelIsolatedIndex (count rest Original)
open CancelEntryReached (Reached)
open BankTable (descriptor)
open PlacementContext (base Pointers)
variable {s t u v w : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {i : Ptr} {m n : Nat} {corrected packed : Bool}

open CollectSequence (bind refused)
open CancelEntryAccount (Selected)
open CancelIsolatedIndex (cursor)
open CancelIsolatedBank (position load target)
open CancelWalkBank (Tail)
open CancelPriorSetup (staged setup)
open CancelClockLookup (depth)
open CollectView (View)
open CancelEntryIsolated (resume expired)
open CancelIsolatedPath (prior commit persist)
open CancelClockLookup (number)
open CancelClockService (now)
open CancelPriorBank (state)
variable {z post : SvmState} {ctx : Ptr}
open CancelPriorStart (before finish)
open CancelClockLookup (order addr)
open IndividualRead (terms Codec)
open PackedBytes (atOffset)
open RestingBalance (opened)

open CancelFinishInput (Context address row)
open CancelRightsBranch (needs)
open CancelClockService (slot)

def required (corrected packed : Bool) (s : SvmState) (p len : Ptr)
    (xs : List SerializedAccSpec) (e : Governance.Env) :=
  let y := rows s p xs
  needs corrected y.ma y.actor.account.key (row s p len xs packed) 0 e.clock.slot e.clock.time

def available (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (packed : Bool) :=
  let recd := row s p len xs packed
  opened recd (terms recd)

def release (packed : Bool) (p len tail i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (s : SvmState) (ctx : Ptr) : SolanaM Unit := do
  let revision := CancelShape.revision (BankWire.message s p xs len)
  let a := slots p xs len
  let pos := dataPtr (cursor p xs i)
  let total := word (position s p xs i) 137
  let next ← commit ctx (dataPtr a.ma) (dataPtr a.exec) pos (dataPtr a.layout) tail revision total
  persist (dataPtr a.order) (number s p len xs packed) tail revision next (expired s p len xs e packed) packed

def assess (s : SvmState) (p ctx : Ptr) (xs : List SerializedAccSpec) (i : Ptr) :=
  CancelKeeperWalk.isolated ctx (dataPtr (cursor p xs i)) (word (position s p xs i) 137)

variable (input : Context s z p len tail xs packed i)
include input

theorem active : CancelFunds.active tail z = .ok () w ↔
    available s p len xs packed ∧ w = z := by
  have limit := IndividualRead.room input.codec
  rw [input.offset,CancelFundsRead.live input.image (by rw [input.width];exact limit)]
  rfl

theorem total : loadU64 (dataPtr (cursor p xs i)) 137 z =
    .ok (word (position s p xs i) 137) z := by
  have eq : z.readU64 (dataPtr (cursor p xs i)+137) = word (position s p xs i) 137 :=
    OwnerRead.wordAt input.position 137 (by rw [input.size];decide)
  rw [← eq]
  rfl

variable (time : (now u).toBitVec.toInt = e.clock.time)
include time

theorem branch :
    CancelRights.keeper corrected (keyPtr (accPtr p xs 0)) (dataPtr (accPtr p xs 4)) (now u)
      (expired s p len xs e packed) z = .ok (required corrected packed s p len xs e) z := by
  rw [CancelRightsRead.branch input.signer input.margin (by rw [input.marginSize];decide),time]
  rfl

omit input time in
theorem choose (guard : SolanaM Unit) (check : SolanaM Bool) (test next : SolanaM Unit)
    {P : Prop} {b : Bool} (accepted : ∀ t, guard z = .ok () t ↔ P ∧ t = z)
    (reply : check z = .ok b z) :
    (do
      guard
      if ← check then test
      next : SolanaM Unit) z = .ok () post ↔
    P ∧ (if b then ∃ w, test z = .ok () w ∧ next w = .ok () post else next z = .ok () post) := by
  rw [bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨w,first,op⟩
    obtain ⟨good,rfl⟩ := (accepted w).mp first
    refine ⟨good,?_⟩
    rw [bind reply] at op
    cases b <;> simp only [ite_true,Bool.false_eq_true,ite_false,bind_ok_iff,OwnerContext.one] at op ⊢ <;> exact op
  · rintro ⟨good,op⟩
    refine ⟨z,(accepted z).mpr ⟨good,rfl⟩,?_⟩
    rw [bind reply]
    cases b <;> simp only [ite_true,Bool.false_eq_true,ite_false,bind_ok_iff,OwnerContext.one] at op ⊢ <;> exact op

theorem decision :
    finish corrected packed p len tail i xs e s u ctx z = .ok () post ↔
    available s p len xs packed ∧
    (if required corrected packed s p len xs e then
      ∃ v, assess s p ctx xs i z = .ok () v ∧
        release packed p len tail i xs e s ctx v = .ok () post
    else release packed p len tail i xs e s ctx z = .ok () post) := by
  have step := branch (corrected:=corrected) input time
  unfold finish
  dsimp only [slots]
  rw [bind (total input)]
  exact choose (CancelFunds.active tail) _ (assess s p ctx xs i)
    (release packed p len tail i xs e s ctx) (fun _ => active input) step

end Program.CancelFinishBranch
