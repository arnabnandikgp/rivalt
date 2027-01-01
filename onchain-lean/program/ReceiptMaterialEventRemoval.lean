import ReceiptMaterialEventFields
import ReceiptMaterialEventPair

namespace Program.ReceiptMaterialEventRemoval
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open ReceiptMaterialRule
open ReceiptMaterialWire
open AccountView (keyPtr dataPtr)
open ReceiptFinalWords
open ReceiptMaterialData (Width)
open FundBuffer (Prefix headerBytes)
open EventBuffer (descriptor)
open Governance (field)
open AdlPermitRule (address)
open CollectSequence (bind)
open SweepFeesBuffer (constant octet)
open FlatDefaultRule (advance)
variable {s t u : SvmState} {b : Bundle} {q : Slots} {p : Ptr} {qty wt cash x : Pair}
open FlatDefaultEventInput (stored)
open ReceiptMaterialEventInput (Sources Args)
open ReceiptMaterialEventFields (generation)
open ReceiptMaterialEventPair (wide)

def initial (p : Ptr) (b : Bundle) :=
  headerBytes p 163 0x69ba7d4503072022 ++ field b.r.raw 10 36 ++ field b.r.raw 78 2 ++
    address b.ip ++ advance b.ex 108 ++ [1] ++ field b.r.raw 80 10 ++ encode 8 1 ++
    field b.r.raw 98 8

def start (q : Slots) : SolanaM Ptr := do
  let p ← FundBuffer.header 184 163 0x69ba7d4503072022
  let e := p+16
  memcpy (e+9) (dataPtr q.r+10) 36
  memcpy (e+45) (dataPtr q.r+78) 2
  memcpy (e+47) (keyPtr q.ip) 32
  memcpy (e+79) (dataPtr q.ex+108) 8
  storeU8 e 87 1
  memcpy (e+88) (dataPtr q.r+80) 10
  storeU64 e 98 1
  memcpy (e+106) (dataPtr q.r+98) 8
  return p

theorem written (src : Sources s q b) (w : Width b) (room : released b)
    (depth : 184 ≤ s.stackSp.toNat) :
    let p := s.stackSp-184
    ∃ t, start q s = .ok p t ∧ Prefix 184 s t p (initial p b) 114 := by
  have sz := w.r
  obtain ⟨_,op,h⟩ := FundBuffer.startHeader s 184 163 0x69ba7d4503072022
    (by decide) (by decide) depth
  obtain ⟨_,o1,a⟩ := h.field src.receipt 10 36 (by omega)
  obtain ⟨_,o2,c⟩ := a.field src.receipt 78 2 (by omega)
  obtain ⟨_,o3,d⟩ := c.copy (stored src.ip) 32 (width ..)
  obtain ⟨_,o4,e⟩ := d.copy (generation src w room) 8 (width ..)
  obtain ⟨_,o5,f⟩ := octet e 1
  obtain ⟨_,o6,g⟩ := f.field src.receipt 80 10 (by omega)
  obtain ⟨_,o7,k⟩ := constant g 1
  obtain ⟨u,o8,z⟩ := k.field src.receipt 98 8 (by omega)
  refine ⟨u,?_,z⟩
  rw [start,bind op]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o6,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o7,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o8,?_⟩
  rfl

def finish (qty wt cash : Pair) (p : Ptr) : SolanaM Unit := do
  let e := p+16
  storeU64 e 114 qty.lo
  storeU64 e 122 qty.hi
  storeU64 e 130 wt.lo
  storeU64 e 138 wt.hi
  storeU64 e 146 cash.lo
  storeU64 e 154 cash.hi
  storeU8 e 162 0

theorem body (args : Args b qty wt cash x) (h : Prefix 184 s t p (initial p b) 114) :
    ∃ u, finish qty wt cash p t = .ok () u ∧
      Prefix 184 s u p (descriptor p 163 ++ removed b) 163 := by
  obtain ⟨_,_,o1,o2,a⟩ := wide h qty args.quantity
  obtain ⟨_,_,o3,o4,c⟩ := wide a wt args.weight
  obtain ⟨_,_,o5,o6,d⟩ := wide c cash args.funds
  obtain ⟨u,o7,z⟩ := octet d 0
  refine ⟨u,?_,?_⟩
  · rw [finish]
    refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o6,?_⟩
    exact o7
  · simp only [initial,headerBytes,removed,List.append_assoc] at z ⊢
    exact z

theorem parts (q : Slots) (qty wt cash : Pair) :
    ReceiptMaterial.removed q.ip q.ex q.r qty wt cash = (do
      let p ← start q
      finish qty wt cash p
      sysLogData p 1 : SolanaM Unit) := by
  simp only [ReceiptMaterial.removed,start,FundBuffer.header,Owner.seed,UInt64.zero_add,
    finish,GovernRole.assoc,CreateInvoke.pureBind]

theorem logged (src : Sources s q b) (w : Width b) (room : released b)
    (args : Args b qty wt cash x) (depth : 184 ≤ s.stackSp.toNat) :
    ∃ t, ReceiptMaterial.removed q.ip q.ex q.r qty wt cash s = .ok () t ∧
      GovernEmit.Emits s t (removed b) := by
  obtain ⟨_,a,h⟩ := written src w room depth
  obtain ⟨_,d,out⟩ := body args h
  have size : (removed b).length = 163 := by
    have len := out.length
    simp only [descriptor,List.length_append,Wire.width] at len
    omega
  have done := EventBuffer.finishAt 163 (by decide) out.frame size
  exact ⟨_,by rw [parts,bind a,bind d];exact done,
    OwnerEmit.loggedTrace _ out.frame.trace,out.frame.keeps⟩

end Program.ReceiptMaterialEventRemoval
