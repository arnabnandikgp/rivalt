import FlatDefaultEventStart

namespace Program.FlatDefaultEventEnd
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open FundBuffer (Prefix Source headerBytes)
open EventBuffer (descriptor)
open Governance (field asBytes)
open AdlPermitRule (address)
open CollectSequence (bind)
open SweepFeesBuffer (constant octet)

open FlatDefaultData (Data Width)
open FlatDefaultRows (Rows changed)
open FlatDefaultSpace (Space)
open FlatDefaultRead (Journal)
open FlatDefaultFunds (Balances)

open FlatDefaultEventInput (Sources)
open FlatDefaultDebt (low high)
open FlatDefaultReserve (atom returned)
open FlatDefaultBudget (nfit rfit)

open FlatDefaultEventStart (initial start)
open WideValue (join)

theorem pair (x y : Ptr) :
    encode 8 x.toNat ++ encode 8 y.toNat = encode 16 (join x y) := by
  have h := (Output.recover (encode 8 x.toNat ++ encode 8 y.toNat)).2
  rw [List.length_append,width,width,ObservePrice.append,width,roundTrip 8 _ x.toNat_lt,
    roundTrip 8 _ y.toNat_lt] at h
  exact h.symm

def middle (p : Ptr) (b : Bundle) :=
  initial p b ++ address b.v ++ address b.w ++ encode 8 (draw b) ++
    encode 8 (refund b) ++ encode 16 (face b)

abbrev amounts (q : Slots) (b : Bundle) (p : Ptr) :=
  FlatDefault.eventAmounts (p+16) q.v q.w (atom b) (returned b) (low b) (high b)

abbrev last (q : Slots) (p : Ptr) :=
  FlatDefault.eventEnd (p+16) q.i q.v q.w q.pool q.j

theorem body (src : Sources s q b) (acc : accounting b) (enc : join (low b) (high b) = face b)
    (h : Prefix 296 s t p (initial p b) 109) :
    ∃ u, amounts q b p t = .ok () u ∧ Prefix 296 s u p (middle p b) 205 := by
  obtain ⟨_,o1,a⟩ := h.copy src.source 32 (width ..)
  obtain ⟨_,o2,c⟩ := a.copy src.vault 32 (width ..)
  obtain ⟨_,o3,d⟩ := constant c (atom b)
  obtain ⟨_,o4,e⟩ := constant d (returned b)
  obtain ⟨_,o5,f⟩ := constant e (low b)
  obtain ⟨u,o6,g⟩ := constant f (high b)
  rw [List.append_assoc _ (encode 8 (low b).toNat),pair,enc,atom,returned,
    nfit acc.2.2.2.1,rfit acc] at g
  refine ⟨u,?_,g⟩
  rw [amounts,FlatDefault.eventAmounts]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
  exact o6

theorem tail (src : Sources s q b) (h : Prefix 296 s t p (middle p b) 205) :
    ∃ u, last q p t = .ok () u ∧ Prefix 296 s u p (descriptor p 277 ++ event b) 277 := by
  obtain ⟨_,o1,f1⟩ := h.copy src.pending 16 (width ..)
  obtain ⟨_,o2,f2⟩ := f1.copy src.pool 16 (width ..)
  obtain ⟨_,o3,f3⟩ := f2.copy src.left 8 (width ..)
  obtain ⟨_,o4,f4⟩ := f3.copy src.right 8 (width ..)
  obtain ⟨_,o5,f5⟩ := f4.copy src.funded 8 (width ..)
  obtain ⟨_,o6,f6⟩ := f5.copy src.gross 8 (width ..)
  obtain ⟨u,o7,f7⟩ := f6.copy src.journal 8 (width ..)
  refine ⟨u,?_,?_⟩
  · rw [last,FlatDefault.eventEnd]
    refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),_,o6,?_⟩
    exact o7
  · simp only [middle,initial,headerBytes,event,List.append_assoc] at f7 ⊢
    exact f7

end Program.FlatDefaultEventEnd
