import BankExtra

namespace Program.BankCount
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankPair BankWire
variable {s t : SvmState} {p len : Ptr} {a d : SerializedAccSpec}
    {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

open BankExtra OwnerEvents
variable {xs : List SerializedAccSpec}

def Refused (s : SvmState) (p : Ptr) :=
  ∃ code scratch, Owner.entry p s = .err code scratch ∧
    traceOf scratch = traceOf s ∧ OwnerReceipt.visible s (Owner.entry p s) = s

theorem other (wire : ValidSerializedInput s p xs len)
    (pair : xs.length ≠ 2) (triple : xs.length ≠ 3) :
    Owner.entry p s = .err Err.invalidAccountData s := by
  have num : Input.numAccounts p s = .ok (UInt64.ofNat xs.length) s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq]
  have neq (i : Ptr) (no : xs.length ≠ i.toNat) : UInt64.ofNat xs.length ≠ i := by
    rw [Ne,← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
    exact no
  simp only [Owner.entry,Bind.bind,SolanaM.bind,num,beq_iff_eq,neq 2 pair,ite_false]
  rw [beq_eq_false_iff_ne.mpr (neq 3 triple)]
  rfl

theorem nonsigner (wire : ValidSerializedInput s p xs len) (three : xs.length = 3)
    (no : ¬ (s.mem (accPtr p xs 0) = ABI.nonDupMarker ∧
      s.readU8 (accPtr p xs 0 + ABI.accIsSignerOffset) ≠ 0)) :
    Refused s p := by
  have num : Input.numAccounts p s = .ok 3 s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq,three]
    rfl
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  have parse := wire.parse3_valid (by omega)
  by_cases marker : s.mem (accPtr p xs 0) = ABI.nonDupMarker
  · have sig : s.readU8 (accPtr p xs 0 + ABI.accIsSignerOffset) = 0 := by
      exact Classical.byContradiction (fun sign => no ⟨marker,sign⟩)
    have first := (requireNonDup_ok_iff _ Err.invalidAccountData s s).mpr ⟨marker,rfl⟩
    have auth : requireSigner (accPtr p xs 0) Err.missingRequiredSignature s =
        .err Err.missingRequiredSignature s := by
      change SolanaM.require (s.readU8 (accPtr p xs 0 + ABI.accIsSignerOffset) != 0) _ s = _
      rw [sig]
      rfl
    have failed : Owner.entry p s = .err Err.missingRequiredSignature s := by
      simp only [Owner.entry,Bind.bind,SolanaM.bind,num,show ((3 : UInt64) == 2) = false by decide,
        beq_self_eq_true,Bool.false_eq_true,ite_false,ok,parse,first,auth]
    exact ⟨_,s,failed,rfl,by rw [failed];rfl⟩
  have first : requireNonDup (accPtr p xs 0) Err.invalidAccountData s =
      .err Err.invalidAccountData s := by
    change SolanaM.require (s.mem (accPtr p xs 0) == ABI.nonDupMarker) _ s = _
    rw [beq_eq_false_iff_ne.mpr marker]
    rfl
  have failed : Owner.entry p s = .err Err.invalidAccountData s := by
    simp only [Owner.entry,Bind.bind,SolanaM.bind,num,show ((3 : UInt64) == 2) = false by decide,
      beq_self_eq_true,Bool.false_eq_true,ite_false,ok,parse,first]
  exact ⟨_,s,failed,rfl,by rw [failed];rfl⟩

end Program.BankCount
