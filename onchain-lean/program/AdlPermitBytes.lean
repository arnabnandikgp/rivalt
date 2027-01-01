import AdlPermitEligibility
import AdlPermitPlan
import MarketReservesWrite
import FundBuffer

namespace Program.AdlPermitBytes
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
open AdlPermitFields (Data Width)
open AdlPermitPlan (admitCase)
open FundChunk (Chunk)
open CollectSequence (bind)
variable {slot : UInt64} {k : UInt8} {d : Ptr}

theorem split (xs : Bytes) (i n m : Nat) : (xs.drop i).take (n+m) =
    (xs.drop i).take n ++ (xs.drop (i+n)).take m := by
  rw [← List.drop_drop]
  exact List.take_add

theorem encoding {a : Raw} {i : Nat} (h : i+32 ≤ a.data.length) :
    field a i 32 = asBytes (key a i) := by
  obtain ⟨bound,back⟩ := Output.recover (field a i 32)
  rw [show (field a i 32).length = 32 by simp [field];omega] at bound back
  rw [asBytes,key,BitVec.toNat_ofNat,Nat.mod_eq_of_lt (show Wire.read a.data i 32 < 2^256 from bound)]
  exact back.symm

structure Facts (b : Bundle) (msg : Bytes) : Prop where
  len : 89 ≤ msg.length
  wide : 198 ≤ b.e.raw.data.length
  option : named msg = true → 121 ≤ msg.length
  absent : named msg = false → (msg.drop 88).take 1 = [0]
  domain : field b.e.raw 10 32 = address b.d
  market : field b.e.raw 42 4 = mid b
  generation : field b.e.raw 94 8 = field b.ip.raw 129 8
  policy : field b.e.raw 54 8 = field b.risk.raw 214 8

theorem facts (h : admitCase rt slot msg b rest k) : Facts b msg := by
  have w := AdlPermitFields.width h.2.2.1
  have e := w.e
  have ip := w.ip
  have risk := w.risk
  obtain ⟨parent,⟨len,choice⟩,scope,_⟩ := h.2.2.2.2
  obtain ⟨_,domain,_,market,_,policy⟩ := parent.2.2.1.2
  have gen := scope.2.2.2.2.2.2.1
  refine ⟨len,e,?_,?_,?_,market,?_,?_⟩
  · rcases choice with z|⟨_,l⟩
    · simp [named,z]
    · exact fun _ => l
  · intro no
    rcases choice with z|⟨tag,_⟩
    · rw [List.take_one]
      simp [z]
    · simp [named,tag] at no
  · rw [encoding (by omega),domain];rfl
  · rw [← AdlPermitPageData.wordBytes (by omega),← AdlPermitPageData.wordBytes (by omega),gen]
  · rw [← AdlPermitPageData.wordBytes (by omega),← AdlPermitPageData.wordBytes (by omega),policy]

theorem caseSlice (f : Facts b msg) :
    (b.e.raw.data.drop 10).take 44 = address b.d ++ mid b ++ field b.e.raw 46 8 := by
  rw [split _ 10 32 12,split _ (10+32) 4 8, List.append_assoc]
  change field b.e.raw 10 32 ++ (field b.e.raw 42 4 ++ field b.e.raw 46 8) = _
  rw [f.domain,f.market]

theorem message (f : Facts b msg) :
    (msg.drop 16).take (if named msg then 105 else 73) =
      (msg.drop 16).take 72 ++ optionBytes msg := by
  cases yes : named msg
  · simp only [optionBytes,yes,Bool.false_eq_true,ite_false]
    rw [split _ 16 72 1]
    exact congrArg _ (f.absent yes)
  · simp only [optionBytes,yes,ite_true]
    exact split _ 16 72 33

end Program.AdlPermitBytes
