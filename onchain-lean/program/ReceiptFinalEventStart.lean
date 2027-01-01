import ReceiptFinalEventInput
import FlatDefaultEventEnd

namespace Program.ReceiptFinalEventStart
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptFinalWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptFinalHistorical
open ReceiptFinalData (Data Width)
open ReceiptFinalWords (Pair)
open ReceiptFinalMath (val)
open ReceiptFinalFields (Field piece)
open ReceiptFinalReserve (funds claimsChecked)
open SweepFeesEligible (load requireStep)
open LaneEndSigns (wordNat)

open ReceiptFinalOffer (amountWord dustWord release one dust encoded finish)
open ReceiptFinalSpace (Space)
open SweepFeesMath (plus minus)

open FundBuffer (Prefix Source headerBytes)
open EventBuffer (descriptor)
open Governance (field asBytes)
open AdlPermitRule (address)
open CollectSequence (bind)
open SweepFeesBuffer (constant)
open ReceiptFinalRows (Rows changed)
open FlatDefaultRule (advance)

open ReceiptFinalEventInput (Sources)
open FlatDefaultEventEnd (pair)
open WideValue (join)

def initial (p : Ptr) (b : Bundle) :=
  headerBytes p 237 0x09d005c69e196f4e ++ address b.d ++ field b.m.raw 42 4 ++ address b.r ++
    address b.v ++ field b.g.raw 62 32

def start (q : Slots) : SolanaM Ptr := do
  let p ← FundBuffer.header 256 237 0x09d005c69e196f4e
  let e := p+16
  memcpy (e+9) (keyPtr q.d) 32
  memcpy (e+41) (dataPtr q.m+42) 4
  memcpy (e+45) (keyPtr q.r) 32
  memcpy (e+77) (keyPtr q.v) 32
  memcpy (e+109) (dataPtr q.g+62) 32
  return p

theorem written (src : Sources s q b) (w : Width b) (room : 256 ≤ s.stackSp.toNat) :
    let p := s.stackSp-256
    ∃ t, start q s = .ok p t ∧ Prefix 256 s t p (initial p b) 141 := by
  obtain ⟨_,op,h⟩ := FundBuffer.startHeader s 256 237 0x09d005c69e196f4e
    (by decide) (by decide) room
  obtain ⟨_,o1,a⟩ := h.copy src.domain 32 (width ..)
  have midSize : (field b.m.raw 42 4).length = 4 := by
    simp only [field,List.length_take,List.length_drop];have := w.m;omega
  obtain ⟨_,o2,c⟩ := a.copy src.market 4 midSize
  obtain ⟨_,o3,d⟩ := c.copy src.receipt 32 (width ..)
  obtain ⟨_,o4,e⟩ := d.copy src.insurance 32 (width ..)
  have memSize : (field b.g.raw 62 32).length = 32 := by
    simp only [field,List.length_take,List.length_drop];have := w.g;omega
  obtain ⟨u,o5,f⟩ := e.copy src.member 32 memSize
  refine ⟨u,?_,f⟩
  rw [start,bind op]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
  rfl

def middle (p : Ptr) (b : Bundle) :=
  initial p b ++ encode 16 (released b) ++ encode 8 (refund b) ++ encode 16 (carry b) ++ advance b.g 95

def fields (q : Slots) (b : Bundle) (p : Ptr) : SolanaM Unit := do
  let e := p+16
  storeU64 e 141 (release b).lo
  storeU64 e 149 (release b).hi
  storeU64 e 157 (amountWord b)
  storeU64 e 165 (dustWord b)
  storeU64 e 173 0
  memcpy (e+181) (dataPtr q.g+95) 8

theorem body (src : Sources s q b) (ok : eligible b) (h : Prefix 256 s t p (initial p b) 141) :
    ∃ u, fields q b p t = .ok () u ∧ Prefix 256 s u p (middle p b) 189 := by
  obtain ⟨_,o1,a⟩ := constant h (release b).lo
  obtain ⟨_,o2,c⟩ := constant a (release b).hi
  have enc : join (release b).lo (release b).hi = released b := encoded ok
  rw [List.append_assoc _ (encode 8 (release b).lo.toNat),pair,enc] at c
  obtain ⟨_,o3,d⟩ := constant c (amountWord b)
  obtain ⟨_,o4,e⟩ := constant d (dustWord b)
  obtain ⟨_,o5,f⟩ := constant e 0
  have zero : join (dustWord b) 0 = carry b := by
    rw [join,UInt64.toNat_zero,Nat.mul_zero,Nat.add_zero,dust ok]
  rw [List.append_assoc _ (encode 8 (dustWord b).toNat),pair,zero,one ok] at f
  obtain ⟨u,o6,g⟩ := f.copy src.sequence 8 (width ..)
  refine ⟨u,?_,g⟩
  rw [fields]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
  exact o6

end Program.ReceiptFinalEventStart
