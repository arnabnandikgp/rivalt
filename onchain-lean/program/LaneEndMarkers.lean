import LaneEndCursor

namespace Program.LaneEndMarkers
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts LaneEndResidual GovernInput
open BankTable (descriptor record)
variable {p len q n seen fault : Ptr} {xs : List SerializedAccSpec} {i used num : Nat}
    (h : BankObserved.Input s p xs len) (frame : Frame s t used)
open BankWithdrawalCursor (marker)
open LaneEndCursor (decrease)

def nextMask (i : UInt8) (seen : Ptr) : Except Ptr Ptr :=
  if i == ABI.nonDupMarker then .ok seen
  else if i == 1 || i == 3 || i == 4 || i == 5 then .error 2040
  else if i < 6 && ((1:UInt64) <<< i.toUInt64 &&& seen) == 0 then
    .ok (seen ||| ((1:UInt64) <<< i.toUInt64))
  else .error 6008

def check (xs : List SerializedAccSpec) (i : Nat) (seen : Ptr) : Nat → Except Ptr Ptr
  | 0 => .ok seen
  | n+1 => match nextMask (marker xs (i+1)) seen with
    | .ok v => check xs (i+1) v n
    | .error e => .error e

def observed (s : SvmState) : Except Ptr Ptr → SvmStep Unit
  | .ok _ => .ok () s
  | .error e => .err e s

def mask (i : UInt8) (seen : Ptr) : SolanaM Ptr := do
  if i == ABI.nonDupMarker then return seen
  SolanaM.require (i != 1 && i != 3 && i != 4 && i != 5) 2040
  let bit := (1:UInt64) <<< i.toUInt64
  SolanaM.require (i < 6 && (bit &&& seen) == 0) 6008
  return seen ||| bit

theorem action (i : UInt8) (seen : Ptr) (s : SvmState) :
    mask i seen s = match nextMask i seen with
      | .ok v => .ok v s
      | .error e => .err e s := by
  have non : (i != 1 && i != 3 && i != 4 && i != 5) =
      !(i == 1 || i == 3 || i == 4 || i == 5) := by simp [bne]
  simp only [mask,nextMask,non]
  cases i == ABI.nonDupMarker <;>
    cases (i == 1 || i == 3 || i == 4 || i == 5) <;>
    cases (decide (i < 6) && ((1:UInt64) <<< i.toUInt64 &&& seen) == 0) <;> rfl

include h frame

theorem sameStep (next : i+1 < xs.length) (nz : n ≠ 0) :
    validate (accPtr p xs i) n seen t =
      (mask (marker xs (i+1)) seen >>= fun v => validate (accPtr p xs (i+1)) (n-1) v) t := by
  have loaded : rawLoadU8 (accPtr p xs (i+1)) t = .ok (marker xs (i+1)) t :=
    congrArg (fun a => SvmStep.ok a t) (BankWithdrawalCursor.read h frame next)
  rw [validate,dite_eq_right nz,MakerClock.bind (BankWithdrawalCursor.next h frame (by omega)),
    MakerClock.bind loaded]
  unfold mask
  split <;> simp only [GovernRole.assoc,CreateInvoke.pureBind]

theorem exactStep (enough : i+1+num ≤ xs.length) (eq : n.toNat = num) :
    validate (accPtr p xs i) n seen t = observed t (check xs i seen num) := by
  induction num generalizing i n seen with
  | zero =>
    have z : n = 0 := UInt64.toNat_inj.mp eq
    rw [z,validate]
    rfl
  | succ num ih =>
    obtain ⟨nz,left⟩ := decrease eq
    rw [sameStep h frame (by omega) nz,check]
    have step := action (marker xs (i+1)) seen t
    cases choice : nextMask (marker xs (i+1)) seen with
    | error e =>
      rw [choice] at step
      exact LaneEndCounter.fail step _
    | ok v =>
      rw [choice] at step
      change mask _ _ _ = .ok v t at step
      rw [MakerClock.bind step]
      exact ih (by omega) left

end Program.LaneEndMarkers
