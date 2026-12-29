import GovernWire
import BankObsolete

namespace Program.BankGovWire
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire GovernWire
variable {xs : List SerializedAccSpec}

/-- Ordered layout errors. The original account and argument bytes are
passed to the body only when the complete declared tuple is present. -/
def layout (n len tag : Ptr) : Option UInt64 :=
  if 8 ≤ len then
    if count tag ≤ n then
      if width tag ≤ len then
        if n = count tag then none else some 6000
      else some Err.invalidInstructionData
    else some Err.notEnoughAccountKeys
  else some Err.invalidInstructionData

abbrev fault (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  layout (UInt64.ofNat xs.length) len (s.readU64 (OwnerPair.message p xs))

def denied (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len code : Ptr) :=
  if 8 ≤ len ∧ count (s.readU64 (OwnerPair.message p xs)) ≤ UInt64.ofNat xs.length then
    GovernWire.reject p (OwnerPair.program p xs len) (count (s.readU64 (OwnerPair.message p xs))) code s
  else .err code s

theorem route (wire : ValidSerializedInput s p xs len) :
    GovernWire.entry p s =
      match fault s p xs len with
      | none => Govern.entry p s
      | some code => denied s p xs len code := by
  have first : Input.firstAccount p = accPtr p xs 0 := by
    unfold accPtr Input.firstAccount
    have offset : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [offset]
    exact (UInt64.add_zero _).symm
  have after : Input.skipAccounts (accPtr p xs 0) (UInt64.ofNat xs.length) s =
      .ok (afterAccsPtr p xs) s := by simpa using wire.skipAccounts_valid 0 (Nat.zero_le _)
  simp only [GovernWire.entry,Input.numAccounts,Bind.bind,SolanaM.bind,first,after,rawLoadU64,
    wire.numAccsEq,wire.ixLenEq,SolanaM.require,decide_eq_true_eq,ge_iff_le,
    loadU64,UInt64.add_zero,beq_iff_eq,Bool.and_eq_true,fault,layout,denied,OwnerPair.message]
  by_cases wide : 8 ≤ len
  · simp only [wide,ite_true,SolanaM.pure,true_and]
    by_cases many : count (s.readU64 (afterAccsPtr p xs+8)) ≤ UInt64.ofNat xs.length
    · simp only [many,ite_true,SolanaM.pure]
      by_cases fits : GovernWire.width (s.readU64 (afterAccsPtr p xs+8)) ≤ len
      · simp only [fits,ite_true,true_and]
        by_cases exactCount : UInt64.ofNat xs.length = count (s.readU64 (afterAccsPtr p xs+8))
        · rw [ite_eq_left exactCount,ite_eq_left exactCount]
          simp only [SolanaM.bind]
          cases Govern.entry p s <;> rfl
        rw [ite_eq_right exactCount,ite_eq_right exactCount]
      simp only [fits,ite_false,false_and]
    simp only [many,ite_false,SolanaM.fail]
  simp only [wide,ite_false,false_and,SolanaM.fail]

end Program.BankGovWire
