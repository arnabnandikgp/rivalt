import LaneCashScan

namespace Program.LaneCashDistinct
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind refused)
open GovernInput (Frame)
open BankWithdrawalCursor (marker)
open LaneCashScan (markers smaller tag)
variable {s t v : SvmState} {p len count : Ptr} {xs : List SerializedAccSpec} {i n used : Nat}
    {k : Key} {x y : Raw} {c : Venue.Tick.Cell} {seen : Ptr}

def stepMask (i : UInt8) (seen : Ptr) : SolanaM Ptr :=
  if i == 255 then pure seen else do
    SolanaM.require (i < 9) 6008
    let bit := (1 : UInt64) <<< i.toUInt64
    SolanaM.require ((seen &&& bit) == 0) 6008
    pure (seen ||| bit)

def insert (i : UInt8) (seen : Ptr) : Option Ptr :=
  if i = 255 then some seen
  else if i < 9 ∧ seen &&& ((1:Ptr) <<< i.toUInt64) = 0
    then some (seen ||| ((1:Ptr) <<< i.toUInt64))
    else none

def fold : List UInt8 → Ptr → Option Ptr
  | [], seen => some (if seen = 0 then 0 else 1)
  | x::xs, seen => (insert x seen).bind (fold xs)

def outcome (s : SvmState) (v : Option Ptr) : SvmStep Ptr :=
  match v with
  | some y => .ok y s
  | none => .err 6008 s

theorem advance (i : UInt8) (seen : Ptr) (s : SvmState) :
    stepMask i seen s = outcome s (insert i seen) := by
  by_cases original : i = 255
  · simp only [stepMask,insert,beq_iff_eq,original,ite_true];rfl
  by_cases low : i < 9
  · by_cases fresh : seen &&& ((1:Ptr) <<< i.toUInt64) = 0
    · simp only [stepMask,insert,beq_iff_eq,original,ite_false,low,fresh,decide_true,
        beq_self_eq_true,and_self,ite_true];rfl
    · simp only [stepMask,insert,beq_iff_eq,original,ite_false,low,fresh,decide_true,
        beq_eq_false_iff_ne.mpr fresh,and_false];rfl
  · simp only [stepMask,insert,beq_iff_eq,original,ite_false,low,decide_false,false_and];rfl

theorem unique (im : BankObserved.Input s p xs len) (fr : Frame s t used)
    (hi : i+n < xs.length) (eq : count.toNat = n) (seen : Ptr) :
    LaneCashGuard.unique (accPtr p xs i) count seen t =
      outcome t (fold (markers xs i n) seen) := by
  induction n generalizing i count seen with
  | zero =>
    have zero : count = 0 := UInt64.toNat_inj.mp eq
    subst count
    rw [LaneCashGuard.unique,dite_eq_left rfl]
    simp only [beq_iff_eq];rfl
  | succ n ih =>
    obtain ⟨ne,sub⟩ := smaller count eq
    have mh : markers xs i (n+1) = marker xs (i+1) :: markers xs (i+1) n := by
      rw [markers,List.range'_succ,List.map_cons];rfl
    rw [LaneCashGuard.unique,dite_eq_right ne,bind (BankWithdrawalCursor.next im fr (i:=i) (by omega)),
      bind (tag im fr (i:=i+1) (by omega)),mh,fold]
    have distribute {c : Prop} [Decidable c] (x y : SolanaM Ptr) (k : Ptr → SolanaM Ptr) :
        ((if c then x else y) >>= k) = (if c then x >>= k else y >>= k) := by split <;> rfl
    suffices same : (stepMask (marker xs (i+1)) seen >>= fun mask =>
      LaneCashGuard.unique (accPtr p xs (i+1)) (count-1) mask) t =
        outcome t ((insert (marker xs (i+1)) seen).bind (fold (markers xs (i+1) n))) by
      simp only [stepMask,distribute,GovernRole.assoc] at same
      exact same
    have op := advance (marker xs (i+1)) seen t
    cases put : insert (marker xs (i+1)) seen with
    | none =>
      rw [put,outcome] at op
      rw [refused op];rfl
    | some mask =>
      rw [put,outcome] at op
      rw [bind op,ih (i:=i+1) (by omega) sub];rfl

end Program.LaneCashDistinct
