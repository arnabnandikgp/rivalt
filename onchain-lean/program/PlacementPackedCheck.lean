import PlacementPackedTrailer

namespace Program.PlacementPackedCheck
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBranchStart (endArgs buffer prepared)
open PlacementBankTail (rest count)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {k : Key} {b : UInt8} {used : Nat} {mask : Ptr}
open PlacementPackedTrailer
open CollectMask (Tracked)

def check (p len : Ptr) (xs : List SerializedAccSpec) (dest last : Ptr) : SolanaM Ptr := do
  if (← loadU64 last 0) == 0 then do
    let _ ← PlacementAddresses.legacy dest (OwnerPair.program p xs len)
      (keyPtr (accPtr p xs 7)) (last+8)
    PackedWitness.creation (dataPtr (accPtr p xs 7)) (← loadU64 last 8)
      (accPtr p xs 10) (count xs) dest (OwnerPair.program p xs len) 0
  else pure 0

def Allowed (e : Governance.Env) (ma : Raw) (msg : Bytes) (extra : List Raw) (mask : Ptr) :=
  if rev msg = 0 then
    ∃ k b, e.derive (seeds ma (ident msg)) = some (k,b) ∧
      LegacyUse.Epoch ma (ident msg) ∧ LegacyUse.Absent extra k e.runtime.clearing ∧
      Tracked mask extra [k]
  else mask = 0

def step (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  check p len xs (buffer t) (endArgs s p xs len) (prepared t)

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (fr : Frame s t 792)
    (room : 888 ≤ s.stackSp.toNat)
include h ready fr room

omit h ready in
theorem first : Frame s (prepared t) 832 :=
  compose fr (PlacementBranchStart.frame (by have := fr.level;omega))

theorem replace (neq : rev (BankWire.message s p xs len) ≠ 0) :
    step s t p xs len = .ok 0 (prepared t) := by
  have read := (trailer h ready (first fr room)).1
  rw [step,check,bind read,beq_eq_false_iff_ne.mpr neq];rfl

theorem missing (eq : rev (BankWire.message s p xs len) = 0) (no : answer s t p xs len = none) :
    ∃ code u, step s t p xs len = .err code u := by
  have read := (trailer h ready (first fr room)).1
  obtain ⟨code,v,failed⟩ := PlacementLegacyFind.missing no
  rw [step,check,bind read,eq,beq_self_eq_true,ite_eq_left rfl,refused failed]
  exact ⟨code,v,rfl⟩

theorem found (eq : rev (BankWire.message s p xs len) = 0)
    (yes : answer s t p xs len = some (k,b)) :
    ∃ v, Frame s v 888 ∧ AccountImage.KeyAt v (buffer t) k ∧
      step s t p xs len = PackedWitness.creation (dataPtr (accPtr p xs 7))
        (ident (BankWire.message s p xs len)) (accPtr p xs 10) (count xs) (buffer t)
          (OwnerPair.program p xs len) 0 v := by
  have init := first fr room
  have space : (buffer t).toNat+33 ≤ s.stackSp.toNat := by
    have a := init.level
    change (buffer t).toNat+832 = _ at a
    omega
  obtain ⟨v,op,key,_,next⟩ := PlacementLegacyFind.returned init (by have := init.level;omega) space yes
  refine ⟨v,next,key,?_⟩
  rw [step,check,bind (trailer h ready init).1,eq,beq_self_eq_true,ite_eq_left rfl,bind op,
    bind (trailer h ready next).2]

end Program.PlacementPackedCheck
