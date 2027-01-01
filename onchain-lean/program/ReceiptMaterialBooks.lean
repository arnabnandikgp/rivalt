import ReceiptMaterialStores

namespace Program.ReceiptMaterialBooks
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

open ReceiptMaterialProgress (paidPair debtPair)

theorem cash (im : BytesAt s p b.l.raw.data) (w : Width b) (a : allowed b)
    (ret : retained b) (r : released b) :
    ∃ t, ReceiptMaterialPlan.ledger p (amountWord b) s = .ok () t ∧
      Chain s t p b.l.raw.data (cashImage b) 76 := by
  have wl := w.l
  have alloc := r.2.1
  have hi := r.2.2.1
  unfold allocated cap at alloc
  have prior : (s.readU64 (p+44)).toNat = atoms b.l 44 := read64 im 44 (by omega)
  have plusEq : (s.readU64 (p+44) + amountWord b).toNat = atoms b.l 44 + whole b := by
    rw [plus (by rw [prior,wholeNat a ret];omega),prior,wholeNat a ret]
  obtain ⟨u,o1,h1⟩ := (init im).word 44 _ _ plusEq (by omega)
  have eq : (u.readU64 (p+60)).toNat = atoms b.l 60 := by
    have at60 : (u.readU64 (p+60)).toNat =
        Wire.read (put b.l.raw.data 44 (encode 8 (atoms b.l 44 + whole b))) 60 8 :=
      read64 h1.out.data 60 (by rw [h1.len];omega)
    rw [at60,h1.tail 60 8 (by decide)]
  have minusEq : (u.readU64 (p+60) - amountWord b).toNat = atoms b.l 60 - whole b := by
    rw [minus (by rw [eq,wholeNat a ret];exact hi),eq,wholeNat a ret]
  obtain ⟨_,o2,h2⟩ := h1.word 60 _ _ minusEq (by omega)
  obtain ⟨t,o3,h3⟩ := h2.bump 68 (by omega) r.2.2.2.2.2.2.2.1
  refine ⟨t,?_,h3⟩
  rw [ReceiptMaterialPlan.ledger,load]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  rw [load]
  exact (bind_ok_iff ..).mpr ⟨(),_,o2,o3⟩

theorem ledger (im : Data s q msg b) (w : Width b) (ok : valid b) (a : allowed b)
    (r : released b) (img : BytesAt t (dataPtr q.g) b.g.raw.data) :
    ∃ u, ReceiptMaterialPlan.post (dataPtr q.g) (marked s q) t = .ok () u ∧
      Chain t u (dataPtr q.g) b.g.raw.data (progressImage b) 103 := by
  have wg := w.g
  have up := ReceiptMaterialProgress.carried im w ok a.1 (markedRead im w ok a.1) ⟨img,wg⟩
  have nz := a.2.2.1
  have left : (t.readU32 (dataPtr q.g+42) - 1).toNat = remaining b.g - 1 := by
    rw [UInt32.toNat_sub_of_le _ _ (UInt32.le_iff_toNat_le.mpr
      (by rw [up.count,UInt32.toNat_one];omega)),up.count,UInt32.toNat_one]
  let x := marked s q
  let m := ReceiptMaterialProgress.next t q x
  let c := paidPair t q x
  let d := debtPair t q x
  have mx : val m = pack (after b) := by rw [←up.net,toUInt]
  obtain ⟨_,o1,h1⟩ := ReceiptMaterialStores.four (init img) 42 _ _ left (by omega)
  obtain ⟨_,o2,h2⟩ := h1.double 46 m.lo m.hi _ mx (by omega)
  obtain ⟨_,o3,h3⟩ := h2.double 62 c.lo c.hi _ up.paid (by omega)
  obtain ⟨_,o4,h4⟩ := h3.double 78 d.lo d.hi _ up.debt (by omega)
  obtain ⟨u,o5,h5⟩ := h4.bump 95 (by omega) r.2.2.2.2.2.2.2.2
  refine ⟨u,?_,h5⟩
  rw [ReceiptMaterialPlan.post,readFour,ReceiptFinalFields.read,ReceiptFinalFields.read,
    ReceiptFinalFields.read]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
  exact o5

theorem dustPosted (im : BytesAt s p b.res.raw.data) (w : b.res.raw.data.length = 100)
    (a : allowed b) (ret : retained b) (ex : b.extra = true) (cnt : q.count = UInt64.ofNat b.size) :
    ∃ t, ReceiptMaterialPlan.retain p q.count (dustWord b) s = .ok () t ∧
      Chain s t p b.res.raw.data (residualImage b) 100 := by
  have count := (ReceiptMaterialInput.nine cnt).mpr ex
  have d : WideValue.join (dustWord b) 0 = dust b := by
    rw [WideValue.join,UInt64.toNat_zero,Nat.mul_zero,Nat.add_zero,dustNat a ret]
  obtain ⟨_,o1,h1⟩ := (init im).double 76 (dustWord b) 0 _ d (by omega)
  obtain ⟨t,o2,h2⟩ := h1.bump 92 (by omega) (ret ex).2
  refine ⟨t,?_,h2⟩
  rw [ReceiptMaterialPlan.retain,ite_eq_left (beq_iff_eq.mpr count)]
  exact (bind_ok_iff ..).mpr ⟨(),_,o1,o2⟩

end Program.ReceiptMaterialBooks
