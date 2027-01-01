import MarketReservesCheck
import BankWithdrawalCursor

namespace Program.MarketReservesInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle rows distinct fixed)
open MarketReservesWire (slots)
open MarketReservesHeader (Images Original)
open BankTable (descriptor member)
open BankSlot (Slot)
open StartInput (Input)
open OrderRule (Row)
open OrderInput (name)
variable {s : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {b : Bundle}
    {rt : StartRule.Runtime} {rest all : List Row} {i : Nat} {r : Row}

/-- StartInput establishes when a duplicate must occur. For the
unchecked authority, also retain which earlier key its byte names. -/
def Reference (xs : List SerializedAccSpec) (all : List Row) :=
  (descriptor xs 5).isDup = true →
    (descriptor xs 5).dupIdx.toNat < 5 ∧ name all (descriptor xs 5).dupIdx.toNat = name all 5

abbrev bundleRows (b : Bundle) (rest : List Row) := rows b ++ rest

def Fresh (all : List Row) (i : Nat) :=
  name all i ∉ (all.take i).map (·.raw.account.key)

theorem fresh (h : Input s p len xs rt all) (hi : i < xs.length) :
    (descriptor xs i).isDup = false ↔ Fresh all i := by
  rw [Bool.eq_false_iff,ne_eq,h.canonical.repeated i hi,Fresh]
  apply not_congr
  constructor
  · rintro ⟨j,lt,eq⟩
    have n := h.count
    have hj : j < all.length := by omega
    rw [name,List.getElem?_eq_getElem hj] at eq
    exact List.mem_map.mpr ⟨all[j],by
      apply List.mem_iff_getElem.mpr
      exact ⟨j,by simp;omega,List.getElem_take ..⟩,eq⟩
  · intro hm
    obtain ⟨x,hx,eq⟩ := List.mem_map.mp hm
    obtain ⟨j,hj,rfl⟩ := List.mem_iff_getElem.mp hx
    rw [List.length_take] at hj
    rw [List.getElem_take] at eq
    refine ⟨j,by omega,?_⟩
    rw [name,List.getElem?_eq_getElem (by omega)]
    exact eq

def Originals (xs : List SerializedAccSpec) :=
  ∀ i, i < 12 → i ≠ 5 → (descriptor xs i).isDup = false

def Separate (all : List Row) :=
  Fresh all 1 ∧ Fresh all 2 ∧ Fresh all 3 ∧ Fresh all 4 ∧ name all 5 ≠ name all 0 ∧
  Fresh all 6 ∧ Fresh all 7 ∧ Fresh all 8 ∧ Fresh all 9 ∧ Fresh all 10 ∧ Fresh all 11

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

theorem many : 12 ≤ xs.length := by
  rw [←h.count,bundleRows,rows]
  simp

theorem marked (hi : i < 12) :
    s.mem (accPtr p xs i) = ABI.nonDupMarker ↔ (descriptor xs i).isDup = false := by
  have idx := Nat.lt_of_lt_of_le hi (many h)
  refine ⟨BankDescriptor.original h.bank idx (BankObserved.initial s),fun orig => ?_⟩
  have mark := BankWithdrawalCursor.read h.bank (BankObserved.initial s) idx
  rw [BankWithdrawalCursor.marker,ite_eq_right (by simp [orig])] at mark
  exact mark

theorem slot (hi : i < 12) (orig : (descriptor xs i).isDup = false)
    (eq : (bundleRows b rest)[i]? = some r) :
    Slot s (accPtr p xs i) r.raw r.funds ∧ r.raw.data.length = (descriptor xs i).dataLen.toNat := by
  have idx := Nat.lt_of_lt_of_le hi (many h)
  rw [Option.some.inj (eq.symm.trans (h.original i idx orig))]
  exact ⟨(BankSlot.setup h.bank.wire h.bank.low (member idx) orig).1,BankTable.size⟩

end Program.MarketReservesInput
