import ReceiptFinalMove
import FlatDefaultTests

namespace Program.ReceiptFinalTests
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

open ReceiptFinalRows (Rows)
open ReceiptFinalFrame (Stable)
open ReceiptFinalMove (Paid)
open ReceiptFinalCover (limits refundTo canFinish releaseTo)
open FlatDefaultChain (Chain)
open CollectSequence (bind)
open FlatDefaultRule (advances)

open FlatDefaultTests (zeroHigh lim proceed)
open FlatDefaultLimits (sequence)

theorem roomChecked (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (h : Paid s t q b) (a : eligible b) : limits q b t = .ok () u ↔ fits b ∧ u = t := by
  have i : BytesAt t (dataPtr q.i) b.i.raw.data := (h.rows.frame.original sp 2 im.i).image
  have j : BytesAt t (dataPtr q.j) b.j.raw.data := (h.rows.frame.original sp 10 im.j).image
  have g : BytesAt t (dataPtr q.g) b.g.raw.data := (h.rows.frame.original sp 13 im.g).image
  have sz := w.j
  have gz := w.g
  have x : t.readU64 (dataPtr q.i+84) = word b.i.raw 84 := OwnerRead.wordAt i 84 w.i
  have c : t.readU64 (dataPtr q.j+196) = word b.j.raw 196 := OwnerRead.wordAt j 196 w.j
  have y : t.readU64 (dataPtr q.g+78) = word b.g.raw 78 := OwnerRead.wordAt g 78 (by omega)
  have z : t.readU64 (dataPtr q.g+86) = word b.g.raw 86 := OwnerRead.wordAt g 86 (by omega)
  have enc : WideValue.join (word b.g.raw 78) (word b.g.raw 86) = debt b.g :=
    FlatDefaultDebt.wide (a:=b.g.raw) g 78 (by omega)
  rw [limits,ReceiptFinalPlan.room,load,load,x,c,requireStep,Bool.and_eq_true,sequence,sequence,
    wordNat,wordNat,show (164:Ptr) = UInt64.ofNat 164 by rfl,
    show (180:Ptr) = UInt64.ofNat 180 by rfl,proceed (lim j 164 (by omega)),
    load,load,y,z,lim j 180 (by omega),zeroHigh,one a,enc]
  simp only [fits,advances,and_assoc,amount]

theorem bounded (x y : Pair) (fit : val y ≤ cap*scale) :
    x.limited = true ∧ (x.add y).limited = true ↔ val x + val y ≤ cap*scale := by
  rw [ReceiptFinalMath.capped,ReceiptFinalMath.capped]
  by_cases le : val x ≤ cap*scale
  · rw [ReceiptFinalMath.addNat (Nat.lt_of_le_of_lt (Nat.add_le_add le fit) (by decide))]
    unfold cap scale at *;omega
  · unfold cap scale at *;omega

theorem finalChecked (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (h : Stable s t q b [10,2,5,8]) (a : eligible b) :
    canFinish q b t = .ok () u ↔ room b ∧ u = t := by
  have l : BytesAt t (dataPtr q.l) b.l.raw.data := (h.original sp 6 im.l).image
  have o : BytesAt t (dataPtr q.pool) b.pool.raw.data := (h.original sp 9 im.pool).image
  have g : BytesAt t (dataPtr q.g) b.g.raw.data := (h.original sp 13 im.g).image
  have sz := w.pool
  have gl := w.l
  have x : t.readU64 (dataPtr q.l+60) = word b.l.raw 60 := OwnerRead.wordAt l 60 (by omega)
  have y : t.readU64 (dataPtr q.l+68) = word b.l.raw 68 := OwnerRead.wordAt l 68 w.l
  have z : t.readU64 (dataPtr q.pool+80) = word b.pool.raw 80 := OwnerRead.wordAt o 80 w.pool
  have n : t.readU64 (dataPtr q.g+95) = word b.g.raw 95 := OwnerRead.wordAt g 95 w.g
  have av : val (piece t (dataPtr q.pool) 48) = available b :=
    (show Field t (dataPtr q.pool) b.pool 88 from ⟨o,w.pool⟩).value 48
  have bound : val (release b) ≤ cap*scale := by rw [encoded a];exact (claimsChecked a).bounded
  rw [canFinish,ReceiptFinalPlan.admit,load,x,requireStep,decide_eq_true_eq,UInt64.le_iff_toNat_le,
    one a,wordNat,ReceiptFinalFields.read,load,load,load,y,z,n,require_ok_iff,
    Bool.and_eq_true,Bool.and_eq_true,Bool.and_eq_true,Bool.and_eq_true,
    bounded _ (release b) bound,encoded a,av,sequence,sequence,sequence,wordNat,wordNat,wordNat]
  simp only [room,advances,and_assoc,settled,atoms]

end Program.ReceiptFinalTests
