import CancelFinishWindow

namespace Program.CancelFinishBoth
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
open CancelFinishBranch (release assess available required)
open CancelCrossReleaseRule (debit)
open RestingBalance (held)
open CancelFundsRead (Allowed)
variable {x ma a q revision next : Ptr} {actor : Key} {margin ip old : Raw}
open CancelFinishAmount (total left Ready)
variable {r l : Ptr}
open CancelFinishCommit (posted update)
open CancelFinishRelease (Written rev)
open CancelIsolatedSelection (Chosen)
open CancelPriorReceipt (Accepted)

def Check (s z w : SvmState) (p len i ctx : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (corrected packed : Bool) :=
  (required corrected packed s p len xs e = true ∧ assess s p ctx xs i z = .ok () w) ∨
  (required corrected packed s p len xs e = false ∧ w = z)

theorem choose (b : Bool) (test next : SolanaM Unit) :
    (if b then ∃ w, test z = .ok () w ∧ next w = .ok () post else next z = .ok () post) ↔
    ∃ w, ((b = true ∧ test z = .ok () w) ∨ (b = false ∧ w = z)) ∧
      next w = .ok () post := by
  cases b <;> simp

variable (got : Reached s t u p len height tail xs e packed)
    (sel : Selected s u v p xs e i)
include got sel

omit sel in
theorem split (pre : Context s z p len tail xs packed i) :
    finish corrected packed p len tail i xs e s u ctx z = .ok () post ↔
    available s p len xs packed ∧
    ∃ w, Check s z w p len i ctx xs e corrected packed ∧
      release packed p len tail i xs e s ctx w = .ok () post := by
  rw [CancelFinishBranch.decision pre got.fixed.lookup.clock.value.now]
  exact and_congr_right fun _ => choose _ (assess s p ctx xs i)
    (release packed p len tail i xs e s ctx)

variable (room : 1144 ≤ v.stackSp.toNat) (h : CancelGateRaw.Runtime s p xs len e)
    (suffix : Tail xs keys) (chosen : Chosen s p xs e i)
    (start : before p (base v) xs i (state v u p len xs i) = .ok () z)
include room h suffix chosen start

theorem framed (op : Check s z w p len i (base v) xs e corrected packed) :
    Context s w p len tail xs packed i ∧ (∃ n, Frame v w n) ∧
    ∃ used, View w (base v) (rest s p xs) used := by
  have enough : 808 ≤ v.stackSp.toNat := by omega
  have bank := CancelPriorBank.bank got sel enough
  have fixed := CancelPriorBank.view got sel enough h suffix chosen
  obtain ⟨pre,⟨n,prior⟩,_⟩ := CancelFinishInput.result got sel enough h suffix chosen start
  obtain ⟨bound,used,view⟩ := CancelFinishWindow.remain bank fixed start
  have level := (CancelPriorBank.started got sel enough).1.level
  have top : (base v).toNat+424 = v.stackSp.toNat := level
  rcases op with ⟨_,op⟩|⟨_,rfl⟩
  · obtain ⟨k,_,fr,_,_,last⟩ := CancelFinishFrame.kept
      (ip:=position s p xs i) (amount:=total (position s p xs i)) (z:=w) view (by omega) pre.position pre.size
      bank.pos op
    have extended := CancelFinishWindow.extend prior fr (by omega)
    exact ⟨CancelFinishInput.retained got sel extended,⟨_,extended⟩,_,last⟩
  · exact ⟨pre,⟨n,prior⟩,used,view⟩

theorem decision :
    finish corrected packed p len tail i xs e s u (base v) z = .ok () post ↔
    available s p len xs packed ∧
    Ready (row s p len xs packed) (position s p xs i) (rev s p len xs) ∧
    ∃ w, Check s z w p len i (base v) xs e corrected packed ∧
      Written s w post p len tail i (base v) xs e packed := by
  have pre := (CancelFinishInput.result got sel (by omega) h suffix chosen start).1
  have high := (CancelPriorBank.bank got sel (by omega)).pos
  have get (w : SvmState) (op : Check s z w p len i (base v) xs e corrected packed) :
      Context s w p len tail xs packed i :=
    (framed (w:=w) (corrected:=corrected) got sel room h suffix chosen start op).1
  rw [split got pre]
  constructor
  · rintro ⟨live,w,ok,last⟩
    have first := get w ok
    obtain ⟨ready,done⟩ := (CancelFinishRelease.decision first high).mp last
    exact ⟨live,ready,w,ok,done⟩
  · rintro ⟨live,ready,w,ok,last⟩
    have first := get w ok
    exact ⟨live,w,ok,(CancelFinishRelease.decision first high).mpr ⟨ready,last⟩⟩

end Program.CancelFinishBoth
