import ReceiptFinalEventStart

namespace Program.ReceiptFinalEvent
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
open ReceiptFinalEventStart (middle start fields)
open ReceiptFinalCover (emit)
open FlatDefaultEventEnd (pair)
open WideValue (join)

def tail (b : Bundle) (p : Ptr) : SolanaM Unit := do
  let e := p+16
  storeU64 e 189 0
  storeU64 e 197 0
  let change := (Pair.units (amountWord b)).neg
  storeU64 e 205 change.lo
  storeU64 e 213 change.hi
  storeU64 e 221 change.lo
  storeU64 e 229 change.hi

theorem last (ok : eligible b) (h : Prefix 256 s t p (middle p b) 189) :
    ∃ u, tail b p t = .ok () u ∧ Prefix 256 s u p (descriptor p 237 ++ event b) 237 := by
  let d := (Pair.units (amountWord b)).neg
  have enc : join d.lo d.hi = (2^128-refund b*scale)%2^128 := by
    change val (Pair.units (amountWord b)).neg = _
    rw [ReceiptFinalMath.neg,ReceiptFinalMath.units,one ok]
  obtain ⟨_,o1,a⟩ := constant h 0
  obtain ⟨_,o2,c⟩ := constant a 0
  rw [List.append_assoc _ (encode 8 (0:Ptr).toNat),pair,show join 0 0 = 0 by rfl] at c
  obtain ⟨_,o3,e⟩ := constant c d.lo
  obtain ⟨_,o4,f⟩ := constant e d.hi
  rw [List.append_assoc _ (encode 8 d.lo.toNat),pair,enc] at f
  obtain ⟨_,o5,g⟩ := constant f d.lo
  obtain ⟨u,o6,r⟩ := constant g d.hi
  rw [List.append_assoc _ (encode 8 d.lo.toNat),pair,enc] at r
  refine ⟨u,?_,?_⟩
  · rw [tail]
    refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
    exact o6
  · simp only [middle,ReceiptFinalEventStart.initial,headerBytes,event,List.append_assoc] at r ⊢
    exact r

def values (q : Slots) (l h n d : Ptr) (p : Ptr) : SolanaM Unit := do
  let e := p+16
  storeU64 e 141 l
  storeU64 e 149 h
  storeU64 e 157 n
  storeU64 e 165 d
  storeU64 e 173 0
  memcpy (e+181) (dataPtr q.g+95) 8

def changes (n : Ptr) (p : Ptr) : SolanaM Unit := do
  let e := p+16
  storeU64 e 189 0
  storeU64 e 197 0
  let change := (Pair.units n).neg
  storeU64 e 205 change.lo
  storeU64 e 213 change.hi
  storeU64 e 221 change.lo
  storeU64 e 229 change.hi

theorem separate (q : Slots) (l h n d : Ptr) :
    ReceiptFinalPlan.event q.d q.m q.r q.v q.g l h n d = (do
      let p ← start q
      values q l h n d p
      changes n p
      sysLogData p 1 : SolanaM Unit) := by
  simp only [ReceiptFinalPlan.event,start,FundBuffer.header,Owner.seed,UInt64.zero_add,
    values,changes,GovernRole.assoc,CreateInvoke.pureBind]

theorem parts (q : Slots) (b : Bundle) :
    emit q b = (do
      let p ← start q
      fields q b p
      tail b p
      sysLogData p 1 : SolanaM Unit) := by
  exact separate q (release b).lo (release b).hi (amountWord b) (dustWord b)

theorem logged (src : Sources s q b) (w : Width b) (ok : eligible b)
    (room : 256 ≤ s.stackSp.toNat) :
    ∃ t, emit q b s = .ok () t ∧ GovernEmit.Emits s t (event b) := by
  obtain ⟨_,a,h⟩ := ReceiptFinalEventStart.written src w room
  obtain ⟨_,c,k⟩ := ReceiptFinalEventStart.body src ok h
  obtain ⟨u,d,out⟩ := last ok k
  have size : (event b).length = 237 := by
    have len := out.length
    simp only [descriptor,List.length_append,Wire.width] at len
    omega
  have done := EventBuffer.finishAt 237 (by decide) out.frame size
  exact ⟨_,by rw [parts,bind a,bind c,bind d];exact done,
    OwnerEmit.loggedTrace _ out.frame.trace,out.frame.keeps⟩

end Program.ReceiptFinalEvent
