import ReceiptMaterialEventFields
import ReceiptMaterialEventPair

namespace Program.ReceiptMaterialEventSettlement
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open ReceiptMaterialRule
open ReceiptMaterialWire
open AccountView (keyPtr dataPtr)
open ReceiptFinalHistorical (atoms)
open ReceiptFinalWords
open WideDivide (pack)
open ReceiptMaterialData (Width)
open FundBuffer (Prefix headerBytes)
open EventBuffer (descriptor)
open Governance (field)
open AdlPermitRule (address)
open CollectSequence (bind)
open SweepFeesBuffer (constant)
open FlatDefaultRule (advance)
variable {s t u : SvmState} {b : Bundle} {q : Slots} {p : Ptr} {qty wt cash x : Pair}
open ReceiptFinalHistorical (remaining paid debt)
open FlatDefaultEventInput (stored)
open ReceiptMaterialEventInput (Sources Args)
open ReceiptMaterialEventFields (progression)
open ReceiptMaterialEventPair (wide)

def initial (p : Ptr) (b : Bundle) :=
  headerBytes p 225 0xd89a3229313b32ea ++ field b.r.raw 10 36 ++ address b.r ++ address b.ip

def start (q : Slots) : SolanaM Ptr := do
  let p ← FundBuffer.header 248 225 0xd89a3229313b32ea
  let e := p+16
  memcpy (e+9) (dataPtr q.r+10) 36
  memcpy (e+45) (keyPtr q.r) 32
  memcpy (e+77) (keyPtr q.ip) 32
  return p

theorem written (src : Sources s q b) (w : Width b) (depth : 248 ≤ s.stackSp.toNat) :
    let p := s.stackSp-248
    ∃ t, start q s = .ok p t ∧ Prefix 248 s t p (initial p b) 109 := by
  obtain ⟨_,op,h⟩ := FundBuffer.startHeader s 248 225 0xd89a3229313b32ea
    (by decide) (by decide) depth
  obtain ⟨_,o1,a⟩ := h.field src.receipt 10 36 (by have := w.r;omega)
  obtain ⟨_,o2,c⟩ := a.copy (stored src.r) 32 (width ..)
  obtain ⟨u,o3,d⟩ := c.copy (stored src.ip) 32 (width ..)
  refine ⟨u,?_,d⟩
  rw [start,bind op]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  rfl

def middle (p : Ptr) (b : Bundle) :=
  initial p b ++ encode 8 (atoms b.ip 57) ++ encode 16 (credit b) ++ encode 16 (cancelled b) ++
    encode 16 (pack (after b)) ++ encode 4 (remaining b.g - 1) ++ advance b.g 95

def fields (q : Slots) (qty x : Pair) (p : Ptr) : SolanaM Unit := do
  let e := p+16
  storeU64 e 109 qty.lo
  storeU64 e 117 (ReceiptMaterialPlan.credit x).lo
  storeU64 e 125 (ReceiptMaterialPlan.credit x).hi
  storeU64 e 133 (ReceiptMaterialPlan.cancelled x).lo
  storeU64 e 141 (ReceiptMaterialPlan.cancelled x).hi
  memcpy (e+149) (dataPtr q.g+46) 16
  memcpy (e+165) (dataPtr q.g+42) 4
  memcpy (e+169) (dataPtr q.g+95) 8

theorem body (src : Sources s q b) (w : Width b) (ok : allowed b) (room : released b)
    (args : Args b qty wt cash x) (h : Prefix 248 s t p (initial p b) 109) :
    ∃ u, fields q qty x p t = .ok () u ∧ Prefix 248 s u p (middle p b) 177 := by
  obtain ⟨net,count,seq⟩ := progression src w ok room
  obtain ⟨_,o1,a⟩ := constant h qty.lo
  rw [args.low] at a
  obtain ⟨_,_,o2,o3,c⟩ := wide a _ args.paid
  obtain ⟨_,_,o4,o5,d⟩ := wide c _ args.debt
  obtain ⟨_,o6,e⟩ := d.copy net 16 (width ..)
  obtain ⟨_,o7,f⟩ := e.copy count 4 (width ..)
  obtain ⟨u,o8,g⟩ := f.copy seq 8 (width ..)
  refine ⟨u,?_,g⟩
  rw [fields]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o6,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o7,?_⟩
  exact o8

def last (x : Pair) (p : Ptr) : SolanaM Unit := do
  let e := p+16
  storeU64 e 177 x.neg.lo
  storeU64 e 185 x.neg.hi
  storeU64 e 193 (ReceiptMaterialPlan.credit x).neg.lo
  storeU64 e 201 (ReceiptMaterialPlan.credit x).neg.hi
  storeU64 e 209 (ReceiptMaterialPlan.cancelled x).neg.lo
  storeU64 e 217 (ReceiptMaterialPlan.cancelled x).neg.hi

theorem changes (args : Args b qty wt cash x) (h : Prefix 248 s t p (middle p b) 177) :
    ∃ u, last x p t = .ok () u ∧ Prefix 248 s u p (descriptor p 225 ++ settled b) 225 := by
  obtain ⟨_,_,o1,o2,a⟩ := wide h _ args.change
  obtain ⟨_,_,o3,o4,c⟩ := wide a _ args.refund
  obtain ⟨_,u,o5,o6,z⟩ := wide c _ args.loss
  refine ⟨u,?_,?_⟩
  · rw [last]
    refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
    exact o6
  · simp only [middle,initial,headerBytes,settled,List.append_assoc] at z ⊢
    exact z

theorem parts (q : Slots) (qty x : Pair) :
    ReceiptMaterial.settled q.ip q.r q.g qty x = (do
      let p ← start q
      fields q qty x p
      last x p
      sysLogData p 1 : SolanaM Unit) := by
  simp only [ReceiptMaterial.settled,start,FundBuffer.header,Owner.seed,UInt64.zero_add,
    fields,last,GovernRole.assoc,CreateInvoke.pureBind]

theorem logged (src : Sources s q b) (w : Width b) (ok : allowed b) (room : released b)
    (args : Args b qty wt cash x) (depth : 248 ≤ s.stackSp.toNat) :
    ∃ t, ReceiptMaterial.settled q.ip q.r q.g qty x s = .ok () t ∧
      GovernEmit.Emits s t (settled b) := by
  obtain ⟨_,a,h⟩ := written src w depth
  obtain ⟨_,c,k⟩ := body src w ok room args h
  obtain ⟨_,d,out⟩ := changes args k
  have size : (settled b).length = 225 := by
    have len := out.length
    simp only [descriptor,List.length_append,Wire.width] at len
    omega
  have done := EventBuffer.finishAt 225 (by decide) out.frame size
  exact ⟨_,by rw [parts,bind a,bind c,bind d];exact done,
    OwnerEmit.loggedTrace _ out.frame.trace,out.frame.keeps⟩

end Program.ReceiptMaterialEventSettlement
