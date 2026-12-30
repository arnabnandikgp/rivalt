import BankActiveProbe

namespace Program.BankActiveWire
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open ActivateWire BankActiveProbe
variable {xs : List SerializedAccSpec}

theorem skipTo (wire : ValidSerializedInput s p xs len) (n k : Nat) (fits : k+n ≤ xs.length) :
    Input.skipAccounts (accPtr p xs k) (UInt64.ofNat n) s = .ok (accPtr p xs (k+n)) s := by
  induction n generalizing k with
  | zero =>
    unfold Input.skipAccounts
    simp only [show UInt64.ofNat 0 = 0 by rfl,↓reduceDIte,Pure.pure,SolanaM.pure,Nat.add_zero]
  | succ n ih =>
    have small : n+1 < 2^64 := by have := wire.lenLt64;omega
    have ne : UInt64.ofNat (n+1) ≠ 0 := by
      intro eq
      have bad := congrArg UInt64.toNat eq
      rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt small] at bad
      simp at bad
    have prev : UInt64.ofNat (n+1)-1 = UInt64.ofNat n := by
      apply UInt64.toNat_inj.mp
      have one : (1 : UInt64).toNat = 1 := rfl
      rw [u64_sub_toNat_noWrap,UInt64.toNat_ofNat',Nat.mod_eq_of_lt small,
        UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega),one]
      · omega
      rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt small,one]
      omega
    unfold Input.skipAccounts
    simp only [ne,↓reduceDIte,bind_ok_iff]
    refine ⟨_,_,wire.nextCursor_at (by omega),?_⟩
    rw [prev,show k+n.succ = k+1+n by omega]
    exact ih _ (by omega)

theorem route (wire : ValidSerializedInput s p xs len) :
    ActivateWire.entry p s =
      if 10 ≤ xs.length then
        if xs.length < 14 ∨ len < 16 then
          short p (OwnerPair.program p xs len) (UInt64.ofNat xs.length) len s
        else if xs.length = 14 then
          match four (accPtr p xs 10) s with
          | .err c t => .err c t
          | .ok _ t => Activate.entry p t
        else Activate.entry p s
      else .err Err.notEnoughAccountKeys s := by
  have first : Input.firstAccount p = accPtr p xs 0 := by
    unfold accPtr Input.firstAccount
    have offset : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [offset]
    exact (UInt64.add_zero _).symm
  have after : Input.skipAccounts (accPtr p xs 0) (UInt64.ofNat xs.length) s =
      .ok (afterAccsPtr p xs) s := by simpa using wire.skipAccounts_valid 0 (Nat.zero_le _)
  have n : (UInt64.ofNat xs.length).toNat = xs.length := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
  have a : 10 ≤ UInt64.ofNat xs.length ↔ 10 ≤ xs.length := by
    rw [UInt64.le_iff_toNat_le,n]
    rfl
  have b : UInt64.ofNat xs.length < 14 ↔ xs.length < 14 := by
    rw [UInt64.lt_iff_toNat_lt,n]
    rfl
  have c : UInt64.ofNat xs.length = 14 ↔ xs.length = 14 := by
    rw [← UInt64.toNat_inj,n]
    rfl
  simp only [ActivateWire.entry,Input.numAccounts,Bind.bind,SolanaM.bind,first,rawLoadU64,
    wire.numAccsEq,SolanaM.require,decide_eq_true_eq,ge_iff_le,Bool.or_eq_true,
    beq_iff_eq,a,b,c]
  by_cases enough : 10 ≤ xs.length
  · simp only [enough,ite_true,SolanaM.pure,after,wire.ixLenEq]
    by_cases early : xs.length < 14 ∨ len < 16
    · simp only [early,ite_true,OwnerPair.program,OwnerPair.message]
    simp only [early,ite_false]
    by_cases exactCount : xs.length = 14
    · have start : Input.skipAccounts (accPtr p xs 0) 10 s = .ok (accPtr p xs 10) s :=
        skipTo wire 10 0 enough
      simp only [exactCount,ite_true,start,SolanaM.bind]
      cases four (accPtr p xs 10) s <;> rfl
    simp only [exactCount,ite_false]
  simp only [enough,ite_false,SolanaM.fail]

end Program.BankActiveWire
