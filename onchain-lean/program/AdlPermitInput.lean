import AdlPermitHeader
import MarketReservesInput

namespace Program.AdlPermitInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open AdlPermitHeader (Images Original)
open BankTable (descriptor member)
open StartInput (Input)
open MarketReservesInput (Fresh fresh)
open OrderInput (name)

def Originals (xs : List SerializedAccSpec) :=
  ∀ i, i < 13 → (descriptor xs i).isDup = false

abbrev Separate (input : List Row) :=
  Fresh input 1 ∧
  Fresh input 2 ∧
  Fresh input 3 ∧
  Fresh input 4 ∧
  Fresh input 5 ∧
  Fresh input 6 ∧
  Fresh input 7 ∧
  Fresh input 8 ∧
  Fresh input 9 ∧
  Fresh input 10 ∧
  Fresh input 11 ∧
  Fresh input 12

theorem separation (b : Bundle) (tail : List Row) :
    Separate (rows b tail) ↔ distinct b := by
  simp only [Separate,Fresh,rows,distinct,name,List.nodup_cons,List.nodup_nil,
    List.map_cons,List.map_nil,List.mem_cons,List.not_mem_nil,List.take_succ_cons,List.take_zero,
    List.getElem?_cons_succ,List.getElem?_cons_zero,Option.map_some,Option.getD_some]
  grind only

variable (h : Input s p len xs rt (rows b rest))
include h

theorem many : 13 ≤ xs.length := by
  rw [←h.count,rows]
  simp

theorem marked {i : Nat} (hi : i < 13) :
    s.mem (accPtr p xs i) = ABI.nonDupMarker ↔ (descriptor xs i).isDup = false := by
  have idx := Nat.lt_of_lt_of_le hi (many h)
  refine ⟨BankDescriptor.original h.bank idx (BankObserved.initial s),fun orig => ?_⟩
  have mark := BankWithdrawalCursor.read h.bank (BankObserved.initial s) idx
  rw [BankWithdrawalCursor.marker,ite_eq_right (by simp [orig])] at mark
  exact mark

theorem canonical : Original s (slots p xs len) ↔ distinct b := by
  rw [←separation b rest]
  have point (i : Nat) (hi : i < 13) :=
    (marked h hi).trans (fresh h (Nat.lt_of_lt_of_le hi (many h)))
  exact and_congr (point 1 (by decide))
    (and_congr (point 2 (by decide))
    (and_congr (point 3 (by decide))
    (and_congr (point 4 (by decide))
    (and_congr (point 5 (by decide))
    (and_congr (point 6 (by decide))
    (and_congr (point 7 (by decide))
    (and_congr (point 8 (by decide))
    (and_congr (point 9 (by decide))
    (and_congr (point 10 (by decide))
    (and_congr (point 11 (by decide))
      (point 12 (by decide))))))))))))

theorem splitSlots (o : Original s (slots p xs len)) : Originals xs := by
  have m := many h
  obtain ⟨d,m,st,role,risk,e,ma,ip,l,r,dst,sys⟩ := o
  intro j hj
  rcases show j = 0 ∨ j = 1 ∨ j = 2 ∨ j = 3 ∨ j = 4 ∨ j = 5 ∨ j = 6 ∨ j = 7 ∨ j = 8 ∨ j = 9 ∨ j = 10 ∨ j = 11 ∨ j = 12 by omega with
    rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
  · rw [Bool.eq_false_iff,ne_eq,h.canonical.repeated 0 (by omega)]
    rintro ⟨_,lt,_⟩
    omega
  · exact (marked h (i:=1) (by decide)).mp d
  · exact (marked h (i:=2) (by decide)).mp m
  · exact (marked h (i:=3) (by decide)).mp st
  · exact (marked h (i:=4) (by decide)).mp role
  · exact (marked h (i:=5) (by decide)).mp risk
  · exact (marked h (i:=6) (by decide)).mp e
  · exact (marked h (i:=7) (by decide)).mp ma
  · exact (marked h (i:=8) (by decide)).mp ip
  · exact (marked h (i:=9) (by decide)).mp l
  · exact (marked h (i:=10) (by decide)).mp r
  · exact (marked h (i:=11) (by decide)).mp dst
  · exact (marked h (i:=12) (by decide)).mp sys

theorem images (o : Original s (slots p xs len)) : Images s (slots p xs len) rt b := by
  have orig := splitSlots h o
  have atSlot (i : Nat) (hi : i < 13) (r : Row) (eq : (rows b rest)[i]? = some r) :
      Slot s (accPtr p xs i) r.raw r.funds := by
    have idx := Nat.lt_of_lt_of_le hi (many h)
    rw [Option.some.inj (eq.symm.trans (h.original i idx (orig i hi)))]
    exact (BankSlot.setup h.bank.wire h.bank.low (member idx) (orig i hi)).1
  exact ⟨h.bank.low,by rw [←h.receiver]; exact (BankLayout.instruction h.bank.wire h.bank.low).2.2,
    atSlot 0 (by decide) b.g rfl,
    atSlot 1 (by decide) b.d rfl,
    atSlot 2 (by decide) b.m rfl,
    atSlot 3 (by decide) b.st rfl,
    atSlot 4 (by decide) b.role rfl,
    atSlot 5 (by decide) b.risk rfl,
    atSlot 6 (by decide) b.e rfl,
    atSlot 7 (by decide) b.ma rfl,
    atSlot 8 (by decide) b.ip rfl,
    atSlot 9 (by decide) b.l rfl,
    atSlot 10 (by decide) b.r rfl,
    atSlot 11 (by decide) b.dst rfl,
    atSlot 12 (by decide) b.sys rfl⟩

end Program.AdlPermitInput
