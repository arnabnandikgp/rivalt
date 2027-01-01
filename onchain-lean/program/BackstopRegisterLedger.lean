import BackstopRegisterOutput
import LaneStartMovement

namespace Program.BackstopRegisterLedger
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BackstopRegisterRule
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {f : Fixed} {k : Bumps}
open BackstopRegisterWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open BackstopRegisterOutput (sizeSource sizeBudget)

theorem source (ms : 162 ≤ f.src.raw.data.length) (ok : allowed msg f) :
    Wire.read (debited msg f) 83 8 = cash f-amount msg ∧
    Wire.read (debited msg f) 101 8 = seq f+1 ∧
    ∀ i, i+32 ≤ 83 → Wire.read (debited msg f) i 32 = Wire.read f.src.raw.data i 32 := by
  have first := (overwrite f.src.raw.data (encode 8 (cash f-amount msg)) 83 (by rw [width];omega)).1
  have fit := ok.2.2.2.2
  unfold debited
  refine ⟨?_,read_put _ _ _ _ (by omega) fit.2,?_⟩
  · rw [disjointPut _ _ _ _ _ (by rw [width];omega) (.inl (by decide))]
    exact read_put _ _ _ _ (by omega) (by omega)
  · intro i hi
    rw [disjointPut _ _ _ _ _ (by rw [width];omega) (.inl (by omega)),
      disjointPut _ _ _ _ _ (by rw [width];omega) (.inl hi)]

theorem budgetWords (bs : 76 ≤ f.b.raw.data.length) (ok : allowed msg f) :
    Wire.read (budget msg f) 60 8 = assigned f+lots msg ∧
    Wire.read (budget msg f) 68 8 = bseq f+1 ∧
    Wire.read (budget msg f) 42 8 = ceiling f := by
  have first := (overwrite f.b.raw.data (encode 8 (bseq f+1)) 68 (by rw [width];omega)).1
  have lim := (word f.b.raw 42).toNat_lt
  rw [LaneEndSigns.wordNat] at lim
  have fit : assigned f + lots msg < 2^64 := Nat.lt_of_le_of_lt ok.2.1 lim
  unfold budget
  refine ⟨read_put _ _ _ _ (by omega) fit,?_,?_⟩
  · rw [disjointPut _ _ _ _ _ (by rw [width];omega) (.inr (by rw [width];decide))]
    exact read_put _ _ _ _ (by omega) ok.2.2.1
  · rw [disjointPut _ _ _ _ _ (by rw [width];omega) (.inl (by decide)),
      disjointPut _ _ _ _ _ (by rw [width];omega) (.inl (by decide))]

theorem rootCash (wide : 44 ≤ msg.length) (f : Fixed) (b : UInt8) :
    Wire.read (margin msg f b) 83 8 = 0 := by
  have a : ((msg.drop 8).take 4).length = 4 := by simp;omega
  simp (disch := simp [width,a]) only [margin,Wire.read,List.drop_append,List.drop_eq_nil_of_le,
    Governance.asBytes,width,a,List.length_append,List.length_cons,List.length_nil]
  rfl

theorem conservation (head : header rt f) (wide : 44 ≤ msg.length) (ok : allowed msg f)
    (k : Bumps) :
    let next := result rt msg f k
    cash next + Wire.read next.root.raw.data 83 8 + Wire.read next.pos.raw.data 45 8 = cash f ∧
    seq next = seq f+1 ∧ bseq next = bseq f+1 ∧
    assigned next = assigned f+lots msg ∧ assigned next ≤ ceiling next ∧ ceiling next = ceiling f := by
  have enough := ok.2.2.2.1
  have limit := ok.2.2.2.2.1
  have one := source head.2.1.2.2.1.2.1 ok
  have two := budgetWords head.2.1.1.2.1 ok
  have paid : Wire.read (position msg f k.pos) 45 8 = amount msg :=
    LaneStartFields.cashField _ _ _ (by omega)
  refine ⟨?_,one.2.1,two.2.1,two.1,?_,two.2.2⟩
  · change Wire.read (debited msg f) 83 8 + Wire.read (margin msg f k.root) 83 8 +
      Wire.read (position msg f k.pos) 45 8 = _
    rw [one.1,rootCash wide,paid]
    omega
  · change Wire.read (budget msg f) 60 8 ≤ Wire.read (budget msg f) 42 8
    rw [two.1,two.2.2]
    exact ok.2.1

end Program.BackstopRegisterLedger
