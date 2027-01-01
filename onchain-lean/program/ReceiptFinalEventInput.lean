import ReceiptFinalCover
import ReceiptFinalRows
import FlatDefaultEventInput

namespace Program.ReceiptFinalEventInput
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

open FlatDefaultEventInput (stored)
open FlatDefaultRead (block decode)

structure Progress (b : Bundle) : Prop where
  member : field (result b).g.raw 62 32 = field b.g.raw 62 32
  finalized : Wire.read (result b).g.raw.data 94 1 = 1
  sequence : Wire.read (result b).g.raw.data 95 8 = atoms b.g 95 + 1

theorem progress (w : Width b) (ok : room b) : Progress b := by
  have sz := w.g
  have f := block b.g.raw.data 94 1 1 (by omega) (by decide)
  have seq := f.next 95 8 _ sz ok.2.2.2.2
  have len : (result b).g.raw.data.length = b.g.raw.data.length := seq.length.trans f.length
  have same : Wire.read (result b).g.raw.data 62 32 = Wire.read b.g.raw.data 62 32 :=
    (seq.before 62 32).trans (f.before 62 32)
  refine ⟨?_,(seq.before 94 1).trans f.here,seq.here⟩
  exact (decode same (by omega)).trans
    (decode (rfl : Wire.read b.g.raw.data 62 32 = _) (by omega)).symm

structure Sources (s : SvmState) (q : Slots) (b : Bundle) : Prop where
  domain : Source s (keyPtr q.d) (address b.d)
  market : Source s (dataPtr q.m+42) (field b.m.raw 42 4)
  receipt : Source s (keyPtr q.r) (address b.r)
  insurance : Source s (keyPtr q.v) (address b.v)
  member : Source s (dataPtr q.g+62) (field b.g.raw 62 32)
  sequence : Source s (dataPtr q.g+95) (advance b.g 95)

theorem ready (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (h : Rows s t u q b changed) (ok : room b) : Sources u q b := by
  have src : Source u (dataPtr q.g) (result b).g.raw.data := h.source 13 im.g
  have len : (result b).g.raw.data.length = b.g.raw.data.length := (h.get 13 (by decide)).2
  have market : Source u (dataPtr q.m) b.m.raw.data := h.frame.original sp 1 im.m
  have g := progress w ok
  have sz := w.g
  refine ⟨stored (h.frame.key sp 0 im.d),market.part 42 4 (by have := w.m;omega),
    stored (h.frame.key sp 12 im.r),stored (h.frame.key sp 5 im.v),?_,?_⟩
  · rw [←g.member]
    exact src.part 62 32 (by omega)
  · exact FlatDefaultEventInput.encoded src 95 8 (by omega) g.sequence

end Program.ReceiptFinalEventInput
