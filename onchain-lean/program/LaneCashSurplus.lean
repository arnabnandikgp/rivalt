import LaneCashPrefix
import BankWitnessKeys

namespace Program.LaneCashSurplus
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame)
open LaneCashFixed (Fixed)
open BankCashAliases (First)
open BankWithdrawalCursor (marker)
open LaneCashScan (markers safe)
open LaneCashDistinct (fold)
open BankCashUnique (Fresh)
open BankWitnessFlag (Full)
open LaneCashWriteSet (writes)
variable {s t : SvmState} {p len m : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}
    {i n used : Nat} {x : Raw} {v w : SvmState} {seen : Ptr}

open scoped Classical

theorem seenKeys :
    fold (markers xs i n) seen =
      if Fresh xs i n seen then some (BankWitnessFlag.extra xs i n seen) else none := by
  induction n generalizing i seen with
  | zero =>
    rw [ite_eq_left (show Fresh xs i 0 seen by intro j lo hi;omega),BankWitnessFlag.nil]
    simp only [beq_iff_eq]
    rfl
  | succ n ih =>
    have mh : markers xs i (n+1) = marker xs (i+1) :: markers xs (i+1) n := by
      rw [markers,List.range'_succ,List.map_cons];rfl
    rw [mh,fold,LaneCashDistinct.insert]
    by_cases orig : marker xs (i+1) = 255
    · rw [ite_eq_left orig,Option.bind_some,ih,BankCashUnique.skip orig,BankWitnessFlag.skip orig]
    rw [ite_eq_right orig]
    have rule := BankCashUnique.record (xs:=xs) (i:=i) (m:=n) (seen:=seen) rfl orig
    split
    · next hit =>
        simp only [Option.bind_some,ih,rule,hit.1,hit.2,true_and,
          BankWitnessFlag.marked hit.1 (m:=n) (seen:=seen)]
    · next miss =>
        rw [ite_eq_right (fun f => miss ⟨(rule.mp f).1,(rule.mp f).2.1⟩)]
        rfl

theorem excess (first : First xs keys) (canon : BankAlias.Canonical xs keys)
    (fixed : Fixed xs) (fit : xs.length ≤ 255) (dup : ¬BankAlias.Distinct keys xs.length) :
    BankWitnessFlag.extra xs 8 (xs.length-9) 0 = 1 := by
  have no : ¬ Full xs 8 (xs.length-9) := by
    intro full
    apply dup
    intro i hi j lt eq
    by_cases early : i < 9
    · have hit := (canon.repeated i hi).mpr ⟨j,lt,eq⟩
      rw [fixed _ early] at hit
      contradiction
    obtain ⟨_,_,_,_,_,ne⟩ := BankWitnessKeys.earliest first hi fit ⟨j,lt,eq⟩
    exact ne (full _ (by omega) (by omega))
  simp [BankWitnessFlag.extra,no]

def Away (keys : Nat → Key) (n : Nat) :=
  ∀ i, 9 ≤ i → i < n → ∀ j, j < 9 → writes j → keys i ≠ keys j

theorem atIndex (j : Nat) (lt : j < 9) :
    safe (UInt8.ofNat j) = true ↔ ¬ writes j := by
  have eq : (UInt8.ofNat j).toNat = j := by rw [UInt8.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  simp only [safe,writes,Bool.and_eq_true,bne_iff_ne,Ne,← UInt8.toNat_inj,eq,
    show (3:UInt8).toNat = 3 by rfl,show (4:UInt8).toNat = 4 by rfl,
    show (5:UInt8).toNat = 5 by rfl,show (8:UInt8).toNat = 8 by rfl]
  omega

theorem writers (first : First xs keys) (canon : BankAlias.Canonical xs keys)
    (fixed : Fixed xs) (fit : xs.length ≤ 255) :
    (markers xs 8 (xs.length-9)).all safe = true ↔ Away keys xs.length := by
  rw [List.all_eq_true]
  constructor
  · intro all i lo hi j small writer eq
    have prior : ∀ k, k < j → keys k ≠ keys i := by
      intro k lt same
      have dup := (canon.repeated j (by omega)).mpr ⟨k,lt,same.trans eq⟩
      rw [fixed _ small] at dup
      contradiction
    have yes := all (marker xs i) (List.mem_map.mpr ⟨i,List.mem_range'.mpr
      ⟨i-9,by omega,by rw [Nat.one_mul];omega⟩,rfl⟩)
    rw [first _ hi _ (by omega) eq.symm prior] at yes
    exact (atIndex j small).mp yes writer
  · intro no x mem
    obtain ⟨i,idx,rfl⟩ := List.mem_map.mp mem
    obtain ⟨k,hk,rfl⟩ := List.mem_range'.mp idx
    simp only [Nat.one_mul]
    by_cases orig : marker xs (8+1+k) = 255
    · rw [orig];rfl
    obtain ⟨lt,same⟩ := BankWitnessKeys.referenced first canon (by omega) fit orig
    generalize digit : marker xs (8+1+k) = v at *
    by_cases small : v.toNat < 9
    · have hit := (atIndex _ small).mpr (fun w => no _ (by omega) (by omega) _ small w same.symm)
      rwa [UInt8.ofNat_toNat] at hit
    have eq : ∀ j : UInt8, j.toNat < 9 → v ≠ j := by intro j hj hit;subst j;contradiction
    simp only [safe,Bool.and_eq_true,bne_iff_ne]
    exact ⟨⟨⟨eq _ (by decide),eq _ (by decide)⟩,eq _ (by decide)⟩,eq _ (by decide)⟩

theorem decision (im : BankObserved.Input s p xs len) (fr : Frame s t used)
    (first : First xs keys) (canon : BankAlias.Canonical xs keys) (fixed : Fixed xs)
    (lo : 9 ≤ xs.length) (fit : xs.length ≤ 255) (dup : ¬BankAlias.Distinct keys xs.length) :
    LaneCashGuard.witnesses (accPtr p xs 8) (UInt64.ofNat xs.length) t =
      if Away keys xs.length then
        if xs.length ≤ 73 then
          if BankWitnessKeys.Distinct keys xs.length then .ok 1 t else .err 6008 t
        else .err 6011 t
      else .err 2040 t := by
  rw [LaneCashWitnesses.decision im lo fr,LaneCashWitnesses.answer]
  have matchKeys : Fresh xs 8 (xs.length-9) 0 ↔ BankWitnessKeys.Distinct keys xs.length :=
    BankWitnessKeys.keysMatch first canon fit
  simp only [writers first canon fixed fit,seenKeys,matchKeys,excess first canon fixed fit dup]
  split
  · split
    · split <;> rfl
    · rfl
  · rfl

end Program.LaneCashSurplus
