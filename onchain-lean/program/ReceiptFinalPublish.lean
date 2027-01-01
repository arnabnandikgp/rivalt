import ReceiptFinalWrites
import ReceiptFinalJournal
import ReceiptFinalTests

namespace Program.ReceiptFinalPublish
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

open ReceiptFinalRows (changed)
open ReceiptFinalWrites (credit debit latch)
open ReceiptFinalJournal (amend residue)
abbrev postIndices : List Nat := [10,2,5,8]

theorem returnedSeq :
    refundTo q b = (do
      credit (dataPtr q.i) (amountWord b)
      amend (dataPtr q.j) (dataPtr q.g) (amountWord b) (dustWord b) : SolanaM Unit) := by
  simp only [refundTo,ReceiptFinalPlan.returned,credit,amend,residue,GovernRole.assoc]

theorem noDraw (im : Data s q msg b) (a : eligible b) (no : ¬ 0 < draw b.r) :
    Rows s s s q b postIndices := by
  have left : ¬ 0 < refund b := by
    intro pos
    exact no (ReceiptFinalMove.positive a pos)
  have h := ReceiptFinalRows.unchanged im left
  refine ⟨⟨Nat.le_refl _,fun _ _ _ => rfl⟩,rfl,rfl,?_,?_⟩
  · simp only [postIndices,List.mem_cons,List.not_mem_nil]
    rintro _ (rfl|rfl|rfl|rfl|e) <;> first | decide | contradiction
  intro i m
  rcases List.mem_cons.mp m with rfl|m
  · change BytesAt s _ (result b).j.raw.data ∧ (result b).j.raw.data.length = b.j.raw.data.length
    simp only [result,staged,no,ite_false]
    exact ⟨im.j.bytes,trivial⟩
  rcases List.mem_cons.mp m with rfl|m
  · change BytesAt s _ (result b).i.raw.data ∧ (result b).i.raw.data.length = b.i.raw.data.length
    simp only [result,staged,no,ite_false]
    exact ⟨im.i.bytes,trivial⟩
  exact h.get i m

theorem returnedRows (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (h : Paid s t q b) (a : eligible b) (pos : 0 < draw b.r) (ok : trusted b) (valid : fits b) :
    ∃ u, refundTo q b t = .ok () u ∧ Rows s t u q b postIndices := by
  have src : BytesAt t (dataPtr q.i) b.i.raw.data := (h.rows.frame.original sp 2 im.i).image
  obtain ⟨u,c,i⟩ := ReceiptFinalWrites.credited src w a ok valid
  have ins : (result b).i = (returned b).i := by simp only [result,staged,pos,ite_true]
  have first := h.rows.add sp 2 (off:=92) (v:=u) (by
    change Chain t u _ _ (result b).i.raw.data _
    rw [ins]
    exact i)
  have j : BytesAt u (dataPtr q.j) b.j.raw.data := (first.frame.original sp 10 im.j).image
  have g : BytesAt u (dataPtr q.g) b.g.raw.data := (first.frame.original sp 13 im.g).image
  obtain ⟨v,l,out⟩ := ReceiptFinalJournal.updated j g w sp a valid
  have jou : (result b).j = (returned b).j := by simp only [result,staged,pos,ite_true]
  refine ⟨v,?_,first.add sp 10 (off:=204) ?_⟩
  · rw [returnedSeq,bind c];exact l
  · change Chain u v _ _ (result b).j.raw.data _
    rw [jou]
    exact out

theorem sequence :
    releaseTo q b = (do
      debit (dataPtr q.l) (amountWord b)
      FlatDefault.available (dataPtr q.pool) (release b).lo (release b).hi
      latch (dataPtr q.g) : SolanaM Unit) := by
  simp only [releaseTo,ReceiptFinalPlan.write,debit,latch,GovernRole.assoc]

theorem written (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (h : Rows s t u q b postIndices) (a : eligible b) (ok : room b) :
    ∃ v, releaseTo q b u = .ok () v ∧ Rows s t v q b changed := by
  have l : BytesAt u (dataPtr q.l) b.l.raw.data := (h.frame.original sp 6 im.l).image
  obtain ⟨x,hx,ledger⟩ := ReceiptFinalWrites.debited l w a ok
  have first := h.add sp 6 ledger
  have pool : BytesAt x (dataPtr q.pool) b.pool.raw.data := (first.frame.original sp 9 im.pool).image
  obtain ⟨y,hy,res⟩ := ReceiptFinalWrites.increased pool w a ok
  have second := first.add sp 9 res
  have g : BytesAt y (dataPtr q.g) b.g.raw.data := (second.frame.original sp 13 im.g).image
  obtain ⟨z,hz,done⟩ := ReceiptFinalWrites.terminal g w ok
  refine ⟨z,?_,second.add sp 13 done⟩
  rw [sequence,bind hx,bind hy];exact hz

end Program.ReceiptFinalPublish
