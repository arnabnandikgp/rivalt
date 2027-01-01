import CohortCloseDrawCall

namespace Program.CohortCloseDrawRoom
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open CohortCloseRule (header)
open CohortCloseView (width)
open AccountView (dataPtr)
open FlatDefaultRule (advances limit cap)
open LaneEndSigns (wordNat)
open SweepFeesEligible (load requireStep)
open FundBuffer (Source)
open CohortCloseFinishStep (Apart)
open FlatDefaultToken (Transfer)
variable {q : CohortCloseWire.Slots} {b : CohortCloseRule.Bundle} {k : CohortClosePlan.Quote}
variable {s t v : SvmState} {p : Ptr} {rt : StartRule.Runtime} {a d : Bytes} {i : Nat}
open CohortCloseDrawInput (Span amount fits)
open FlatDefaultTests (proceed lim zeroHigh)
open FlatDefaultLimits (sequence)

abbrev room (b : CohortCloseRule.Bundle) (k : CohortClosePlan.Quote) :=
  advances b.i 84 ∧ advances b.j 196 ∧ Wire.read b.j.raw.data 148 16 + k.draw < 2^128

theorem limit (im : BytesAt s p a) (i : Nat) (len : i+16 ≤ a.length) :
    Wire.read a i 16 < 2^128 := by
  rw [← WideMemory.read im i len]
  exact WideMemory.size ..

theorem test (im : BytesAt s (dataPtr q.i) b.i.raw.data)
    (jm : BytesAt s (dataPtr q.j) b.j.raw.data) (hd : header rt b) (sz : k.draw ≤ cap) :
    FlatDefault.room (dataPtr q.i) (dataPtr q.j) (amount k) 0 0 0 s = .ok () t ↔
      room b k ∧ t = s := by
  have wj : 204 ≤ b.j.raw.data.length := (width hd).j
  have a : s.readU64 (dataPtr q.i+84) = word b.i.raw 84 := OwnerRead.wordAt im 84 (width hd).i
  have c : s.readU64 (dataPtr q.j+196) = word b.j.raw 196 := OwnerRead.wordAt jm 196 wj
  have r := limit jm 164 (by omega)
  have d := limit jm 180 (by omega)
  rw [FlatDefault.room,load,load,a,c,requireStep,Bool.and_eq_true,sequence,sequence,wordNat,wordNat,
    show (148:Ptr) = UInt64.ofNat 148 by rfl,show (164:Ptr) = UInt64.ofNat 164 by rfl,
    show (180:Ptr) = UInt64.ofNat 180 by rfl,proceed (lim jm 148 (by omega)),
    proceed (lim jm 164 (by omega)),lim jm 180 (by omega)]
  simp only [zeroHigh,UInt64.toNat_zero,Nat.add_zero,fits sz,r,d,true_and,room,advances,and_assoc]

theorem unchanged (m : Source s p a) (sep : Span q b p a.length)
    (mv : Transfer s t q.cash b.cash k.draw) : BytesAt t p a := by
  obtain ⟨l,r⟩ := sep
  apply FundEvent.move m.image
  intro y lo hi
  apply mv.keep _ (Nat.le_trans m.above lo)
  · change ¬inSpanNat (dataPtr q.v) b.v.raw.data.length y
    unfold inSpanNat;unfold Apart at l;omega
  · change ¬inSpanNat (dataPtr q.w) b.w.raw.data.length y
    unfold inSpanNat;unfold Apart at r;omega

end Program.CohortCloseDrawRoom
