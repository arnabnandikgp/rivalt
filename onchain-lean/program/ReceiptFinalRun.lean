import ReceiptFinalPublish
import ReceiptFinalSplit
import ReceiptFinalEvent

namespace Program.ReceiptFinalRun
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
open ReceiptFinalCover (check process close transfer emit)
open ReceiptFinalToken (Service)
open ReceiptFinalPublish (postIndices)
open GovernInput (Frame)
open GovernEmit (Emits)
open FundSpec (Spec)
variable {z w0 : SvmState}

structure Effect (s z : SvmState) (q : Slots) (b : Bundle) : Prop where
  steps : ∃ t u, Paid s t q b ∧ Rows s t u q b changed ∧ Emits u z (event b)

theorem processChecked (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (depth : 696 ≤ s.stackSp.toNat) (hi : s.stackSp.toNat ≤ STACK_MEM_HI.toNat)
    (a : eligible b) (back : backing b) (service : 0 < refund b → Service s q b) :
    Spec s (process q b) (canPost b) (fun u => ∃ t, Paid s t q b ∧ Rows s t u q b postIndices) := by
  have run := ReceiptFinalMove.checked im w sp (by omega) hi a back service
  rw [process]
  by_cases pos : 0 < draw b.r
  · simp only [pos,ite_true,canPost,true_implies]
    constructor
    · rintro ⟨tok,fit⟩
      obtain ⟨t,op⟩ := run.complete tok
      have h := (run.committed op).2
      obtain ⟨u,written,_⟩ := ReceiptFinalPublish.returnedRows im w sp h a pos (back.2 pos) fit
      exact ⟨u,by rw [bind op,bind ((ReceiptFinalTests.roomChecked im w sp h a).mpr ⟨fit,rfl⟩)]
                  exact written⟩
    · intro u op
      simp only [bind_ok_iff,OwnerContext.one] at op
      obtain ⟨t,pay,_,test,write⟩ := op
      obtain ⟨tok,h⟩ := run.committed pay
      obtain ⟨fit,rfl⟩ := (ReceiptFinalTests.roomChecked im w sp h a).mp test
      obtain ⟨v,written,hv⟩ := ReceiptFinalPublish.returnedRows im w sp h a pos (back.2 pos) fit
      rw [written] at write
      cases write
      exact ⟨⟨tok,fit⟩,_,h,hv⟩
  · have zero := ((claimsChecked a).zero (by omega)).2.1
    have idle := ReceiptFinalCover.idle q zero
    have op : transfer q b s = .ok () s := by rw [idle];rfl
    rw [ite_eq_right pos, idle]
    exact ⟨fun _ => ⟨s,rfl⟩,fun h => by cases h; exact
      ⟨fun y => False.elim (pos y),s,(run.committed op).2,ReceiptFinalPublish.noDraw im a pos⟩⟩

theorem issue (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (depth : 696 ≤ s.stackSp.toNat) (a : eligible b)
    (h : Paid s t q b) (before : Rows s t u q b postIndices) (ok : room b) :
    ∃ v z, releaseTo q b u = .ok () v ∧ emit q b v = .ok () z ∧ Effect s z q b := by
  obtain ⟨v,run,rows⟩ := ReceiptFinalPublish.written im w sp before a ok
  have size : 256 ≤ v.stackSp.toNat := by
    rw [rows.level]
    have step := h.called
    rcases step with ⟨_,step⟩|⟨_,step⟩
    · have := step.level;omega
    · rw [step];omega
  have src := ReceiptFinalEventInput.ready im w sp rows ok
  obtain ⟨z,ev,out⟩ := ReceiptFinalEvent.logged src w a size
  exact ⟨v,z,run,ev,⟨t,v,h,rows,out⟩⟩

theorem receipt (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (depth : 696 ≤ s.stackSp.toNat) (hi : s.stackSp.toNat ≤ STACK_MEM_HI.toNat)
    (a : eligible b) (service : backing b → 0 < refund b → Service s q b) :
    Spec s (finish q b) (backing b ∧ canPost b ∧ room b) (fun z => Effect s z q b) := by
  rw [ReceiptFinalCover.split a]
  constructor
  · rintro ⟨back,post,ok⟩
    have run := processChecked im w sp depth hi a back (service back)
    obtain ⟨u,op⟩ := run.complete post
    obtain ⟨t,h,before⟩ := (run.committed op).2
    have checked := (ReceiptFinalTests.finalChecked im w sp before.frame a).mpr ⟨ok,rfl⟩
    obtain ⟨v,z,written,ev,_⟩ := issue im w sp depth a h before ok
    exact ⟨z,by rw [bind ((ReceiptFinalCover.checked im w a).mpr ⟨back,rfl⟩),bind op,
                    close,bind checked,bind written];exact ev⟩
  · intro z op
    simp only [close,bind_ok_iff,OwnerContext.one] at op
    obtain ⟨_,first,u,move,_,check,v,write,log⟩ := op
    obtain ⟨back,rfl⟩ := (ReceiptFinalCover.checked im w a).mp first
    have run := processChecked im w sp depth hi a back (service back)
    obtain ⟨post,t,h,before⟩ := run.committed move
    obtain ⟨ok,rfl⟩ := (ReceiptFinalTests.finalChecked im w sp before.frame a).mp check
    obtain ⟨v',z',a,c,out⟩ := issue im w sp depth a h before ok
    rw [a] at write
    cases write
    rw [c] at log
    cases log
    exact ⟨⟨back,post,ok⟩,out⟩

end Program.ReceiptFinalRun
