import TopUpInsuranceCheck
import MarketReservesInput

namespace Program.TopUpInsuranceAlias
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open TopUpInsuranceRule
variable {s t u z post : SvmState} {p len n pid : Ptr} {xs : List SerializedAccSpec}
    {rt : StartRule.Runtime} {b : Bundle} {rest input out : List Row} {msg : Bytes}
open TopUpInsuranceWire (slots resolve)
open TopUpInsuranceHeader (Images)
open TopUpInsuranceCheck (Original Linked)
open MarketReservesInput (Reference Fresh fresh)
open BankTable (descriptor member)
open BankSlot (Slot)
open StartInput (Input)
open OrderInput (name)
variable {i : Nat} {r : Row}
abbrev bundleRows (b : Bundle) (rest : List Row) := rows b ++ rest

def Originals (xs : List SerializedAccSpec) :=
  ∀ i, i < 9 → i ≠ 5 → (descriptor xs i).isDup = false

def Separate (all : List Row) :=
  Fresh all 1 ∧ Fresh all 2 ∧ Fresh all 3 ∧ Fresh all 4 ∧
    (name all 5 ≠ name all 0 ∧ name all 5 ≠ name all 3) ∧
    Fresh all 6 ∧ Fresh all 7 ∧ Fresh all 8

set_option maxHeartbeats 600000 in
theorem separation (b : Bundle) (tail : List Row) :
    Separate (bundleRows b tail) ↔ distinct b := by
  simp only [Separate,Fresh,bundleRows,rows,fixed,distinct,name,List.cons_append,List.nil_append,
    List.nodup_cons,List.nodup_nil,List.map_cons,List.map_nil,List.mem_cons,List.not_mem_nil,
    List.take_succ_cons,List.take_zero,List.getElem?_cons_succ,List.getElem?_cons_zero,
    Option.map_some,Option.getD_some]
  grind only

variable (h : Input s p len xs rt (bundleRows b rest))
include h

theorem many : 9 ≤ xs.length := by
  rw [←h.count,bundleRows,rows]
  simp

theorem marked (hi : i < 9) :
    s.mem (accPtr p xs i) = ABI.nonDupMarker ↔ (descriptor xs i).isDup = false := by
  have idx := Nat.lt_of_lt_of_le hi (many h)
  refine ⟨BankDescriptor.original h.bank idx (BankObserved.initial s),fun orig => ?_⟩
  have mark := BankWithdrawalCursor.read h.bank (BankObserved.initial s) idx
  rw [BankWithdrawalCursor.marker,ite_eq_right (by simp [orig])] at mark
  exact mark

theorem slot (hi : i < 9) (orig : (descriptor xs i).isDup = false)
    (eq : (bundleRows b rest)[i]? = some r) :
    Slot s (accPtr p xs i) r.raw r.funds ∧ r.raw.data.length = (descriptor xs i).dataLen.toNat := by
  have idx := Nat.lt_of_lt_of_le hi (many h)
  rw [Option.some.inj (eq.symm.trans (h.original i idx orig))]
  exact ⟨(BankSlot.setup h.bank.wire h.bank.low (member idx) orig).1,BankTable.size⟩


variable (ref : Reference xs (bundleRows b rest))
theorem splitSlots :
    Original s (slots p xs len) ↔ Originals xs ∧
      (s.mem (accPtr p xs 5) ≠ 0 ∧ s.mem (accPtr p xs 5) ≠ 3) := by
  have m := many h
  constructor
  · rintro ⟨d,a,y,c,auth,v,i,f⟩
    refine ⟨?_,auth⟩
    intro j hj ne
    rcases show j = 0 ∨ j = 1 ∨ j = 2 ∨ j = 3 ∨ j = 4 ∨ j = 6 ∨ j = 7 ∨ j = 8 by omega
      with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
    · rw [Bool.eq_false_iff,ne_eq,h.canonical.repeated 0 (by omega)]
      rintro ⟨_,lt,_⟩
      omega
    · exact (marked h (i:=1) (by decide)).mp d
    · exact (marked h (i:=2) (by decide)).mp a
    · exact (marked h (i:=3) (by decide)).mp y
    · exact (marked h (i:=4) (by decide)).mp c
    · exact (marked h (i:=6) (by decide)).mp v
    · exact (marked h (i:=7) (by decide)).mp i
    · exact (marked h (i:=8) (by decide)).mp f
  · rintro ⟨orig,auth⟩
    have hit (i : Nat) (lt : i < 9) (ne : i ≠ 5) := (marked h lt).mpr (orig i lt ne)
    exact ⟨hit 1 (by decide) (by decide),hit 2 (by decide) (by decide),
      hit 3 (by decide) (by decide),hit 4 (by decide) (by decide),auth,
      hit 6 (by decide) (by decide),hit 7 (by decide) (by decide),hit 8 (by decide) (by decide)⟩

include ref

theorem authority (o : Originals xs) (k : UInt8) (bound : k.toNat < 5) :
    s.mem (accPtr p xs 5) ≠ k ↔ name (bundleRows b rest) 5 ≠ name (bundleRows b rest) k.toNat := by
  have m := many h
  have idx : 5 < xs.length := by omega
  have mark : s.mem (accPtr p xs 5) = BankWithdrawalCursor.marker xs 5 :=
    BankWithdrawalCursor.read h.bank (BankObserved.initial s) idx
  rw [mark,BankWithdrawalCursor.marker]
  split
  · next dup =>
    obtain ⟨lt,eq⟩ := ref dup
    constructor
    · intro ne same
      have diff : (descriptor xs 5).dupIdx.toNat ≠ k.toNat := fun e => ne (UInt8.toNat_inj.mp e)
      rcases Nat.lt_or_gt_of_ne diff with le|ge
      · have repeated := (h.canonical.repeated k.toNat (by omega)).mpr
          ⟨_,le,eq.trans same⟩
        rw [o k.toNat (by omega) (by omega)] at repeated
        contradiction
      · have repeated := (h.canonical.repeated _ (by omega : (descriptor xs 5).dupIdx.toNat < xs.length)).mpr
          ⟨_,ge,same.symm.trans eq.symm⟩
        rw [o (descriptor xs 5).dupIdx.toNat (by omega) (by omega)] at repeated
        contradiction
    · intro ne equal
      rw [equal] at eq
      exact ne eq.symm
  · next no =>
    refine iff_of_true (fun eq => ?_) ?_
    · rw [←eq] at bound
      exact (by decide : ¬ABI.nonDupMarker.toNat < 5) bound
    · exact fun same => no ((h.canonical.repeated 5 idx).mpr ⟨_,bound,same.symm⟩)

theorem original : Original s (slots p xs len) ↔ distinct b := by
  have m := many h
  rw [splitSlots h,←separation b rest]
  constructor
  · rintro ⟨o,a⟩
    have ok (i : Nat) (lt : i < 9) (ne : i ≠ 5) :=
      (fresh h (i:=i) (by omega)).mp (o i lt ne)
    exact ⟨ok 1 (by decide) (by decide),ok 2 (by decide) (by decide),
      ok 3 (by decide) (by decide),ok 4 (by decide) (by decide),
      ⟨(authority h ref o 0 (by decide)).mp a.1,(authority h ref o 3 (by decide)).mp a.2⟩,
      ok 6 (by decide) (by decide),ok 7 (by decide) (by decide),ok 8 (by decide) (by decide)⟩
  · rintro ⟨c,d,mk,y,a,v,i,f⟩
    have o : Originals xs := by
      intro j hj ne
      apply (fresh h (i:=j) (by omega)).mpr
      rcases show j = 0 ∨ j = 1 ∨ j = 2 ∨ j = 3 ∨ j = 4 ∨ j = 6 ∨ j = 7 ∨ j = 8 by omega
        with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
      · simp [Fresh]
      · exact c
      · exact d
      · exact mk
      · exact y
      · exact v
      · exact i
      · exact f
    exact ⟨o,(authority h ref o 0 (by decide)).mpr a.1,(authority h ref o 3 (by decide)).mpr a.2⟩

end Program.TopUpInsuranceAlias
