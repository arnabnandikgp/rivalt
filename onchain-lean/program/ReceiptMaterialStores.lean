import ReceiptMaterialCash
import ReceiptMaterialRows
import OwnerDual
import CreateGrantStore

namespace Program.ReceiptMaterialStores
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptMaterialRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptMaterialWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptMaterialData (Data Width)
open ReceiptFinalWords (Pair)
open ReceiptFinalFields (Field piece readFour)
open ReceiptFinalHistorical
open ReceiptFinalMath
open ReceiptFinalInterval (byQty)
open SweepFeesEligible (load readByte requireStep)
open CollectSequence (bind)
open LaneEndSigns (wordNat)
open WideDivide (pack)
variable {x y z : Pair}
open ReceiptMaterialExposure
open ReceiptMaterialCash (amountWord dustWord wholeNat dustNat wholeLimit)
open FlatDefaultLimits (sequence)
open FlatDefaultRule (advances)
open SweepFeesMath (plus minus)
open FlatDefaultChain (Chain init)
open ReceiptMaterialRows (Rows changed)
open ReceiptMaterialSpace (Space ptr row)

open StoreImage (Updated)
variable {a d : Bytes} {i off : Nat}

theorem single (h : Chain s t p a d off) (i : Nat) (room : i+1 ≤ a.length)
    (prior : off ≤ i := by decide) :
    ∃ u, storeU8 p (UInt64.ofNat i) 0 t = .ok () u ∧
      Chain s u p a (put d i (encode 1 0)) (i+1) :=
  ⟨_,rfl,h.next room prior (StoreImage.byte h.out.data i 0 (by rw [h.len];exact room)) rfl⟩

theorem half (h : Chain s t p a d off) (i : Nat) (room : i+2 ≤ a.length)
    (prior : off ≤ i := by decide) :
    ∃ u, storeU16 p (UInt64.ofNat i) 0 t = .ok () u ∧
      Chain s u p a (put d i (encode 2 0)) (i+2) :=
  ⟨_,rfl,h.next room prior (OwnerDual.half h.out.data i 0 (by rw [h.len];exact room)) rfl⟩

theorem four (h : Chain s t p a d off) (i : Nat) (u : UInt32) (n : Nat)
    (eq : u.toNat = n) (room : i+4 ≤ a.length) (prior : off ≤ i := by decide) :
    ∃ v, storeU32 p (UInt64.ofNat i) u t = .ok () v ∧
      Chain s v p a (put d i (encode 4 n)) (i+4) := by
  subst n
  exact ⟨_,rfl,h.next room prior (CreateGrantStore.word32 h.out.data i u (by rw [h.len];exact room)) rfl⟩

theorem cleared (im : BytesAt s p b.ex.raw.data) (w : Width b) (r : released b) :
    ∃ t, ReceiptMaterialPlan.unindex p s = .ok () t ∧ Chain s t p b.ex.raw.data (recordImage b) 124 := by
  have := w.ex
  obtain ⟨_,o1,h1⟩ := single (init im) 81 (by omega)
  obtain ⟨_,o2,h2⟩ := half h1 82 (by omega)
  obtain ⟨_,o3,h3⟩ := h2.word 84 0 0 rfl (by omega)
  obtain ⟨_,o4,h4⟩ := h3.double 92 0 0 0 rfl (by omega)
  obtain ⟨_,o5,h5⟩ := h4.bump 108 (by omega) r.2.2.2.2.2.1
  obtain ⟨t,o6,h6⟩ := h5.bump 116 (by omega) r.2.2.2.2.2.2.1
  refine ⟨t,?_,h6⟩
  rw [ReceiptMaterialPlan.unindex]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
  exact o6

theorem parent (im : BytesAt s p b.ma.raw.data) (w : Width b) (a : allowed b)
    (ret : retained b) (r : released b) (cnt : q.count = UInt64.ofNat b.size) :
    ∃ t, ReceiptMaterialPlan.balance p q.count (amountWord b) s = .ok () t ∧
      Chain s t p b.ma.raw.data (parentImage b) 109 := by
  have := w.ma
  have count := ReceiptMaterialInput.nine cnt
  have prior : (s.readU64 (p+83)).toNat = atoms b.ma 83 := read64 im 83 (by omega)
  have amount : (s.readU64 (p+83) + (if q.count == 9 then amountWord b else 0)).toNat =
      atoms b.ma 83 + parentCredit b := by
    simp only [beq_iff_eq,count,parentCredit]
    split
    · have h := r.1 ‹_›
      unfold cap at h
      rw [plus (by rw [prior,wholeNat a ret];omega),prior,wholeNat a ret]
    · rw [UInt64.add_zero,Nat.add_zero,prior]
  obtain ⟨_,o1,h1⟩ := (init im).word 83 _ _ amount (by omega)
  obtain ⟨t,o2,h2⟩ := h1.bump 101 (by omega) r.2.2.2.1
  refine ⟨t,?_,h2⟩
  rw [ReceiptMaterialPlan.balance,load]
  exact (bind_ok_iff ..).mpr ⟨(),_,o1,o2⟩

theorem flat (im : BytesAt s p b.ip.raw.data) (w : Width b) (a : allowed b)
    (ret : retained b) (r : released b) (cnt : q.count = UInt64.ofNat b.size) :
    ∃ t, ReceiptMaterialPlan.position p q.count (amountWord b) (dustWord b) s = .ok () t ∧
      Chain s t p b.ip.raw.data (positionImage b) 157 := by
  have := w.ip
  have count := ReceiptMaterialInput.nine cnt
  have cash : (if q.count == 9 then 0 else amountWord b).toNat = positionCredit b := by
    simp only [beq_iff_eq,count,positionCredit];split <;> first | rfl | exact wholeNat a ret
  have extra : (if q.count == 9 then 0 else dustWord b).toNat = positionDust b := by
    simp only [beq_iff_eq,count,positionDust];split <;> first | rfl | exact dustNat a ret
  obtain ⟨_,o1,h1⟩ := (init im).word 45 _ _ cash (by omega)
  obtain ⟨_,o2,h2⟩ := h1.word 57 0 0 rfl (by omega)
  obtain ⟨_,o3,h3⟩ := h2.double 65 0 0 0 rfl (by omega)
  obtain ⟨_,o4,h4⟩ := h3.double 81 0 0 0 rfl (by omega)
  obtain ⟨_,o5,h5⟩ := h4.double 97 0 0 0 rfl (by omega)
  obtain ⟨_,o6,h6⟩ := h5.double 113 0 0 0 rfl (by omega)
  obtain ⟨_,o7,h7⟩ := h6.bump 129 (by omega) r.2.2.2.2.1
  obtain ⟨t,o8,h8⟩ := h7.word 149 _ _ extra (by omega)
  refine ⟨t,?_,h8⟩
  rw [ReceiptMaterialPlan.position]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o6,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o7,?_⟩
  exact o8

end Program.ReceiptMaterialStores
