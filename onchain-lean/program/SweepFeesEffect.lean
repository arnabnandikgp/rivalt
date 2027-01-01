import SweepFeesRun

namespace Program.SweepFeesEffect
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open SweepFeesWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open SweepFeesMath (plus minus before able)
open LaneEndSigns (wordNat)
open SweepFeesClassify (Balances widths)
open TopUpInsuranceInput (views)
open TopUpInsuranceToken (Payment)
open GovernInput (Frame keyAfter)
open LeanSVM.Verify.CpiInvokeAuto
open CashPacket (Packet Staged invoke layout)
open CashSigner (group stage)
variable {x : Ptr}
open SweepFeesSigner (Input transfer beginAt actual Sent)
open FundSpec (Spec)
open SweepFeesToken (Service safe send Return)
open TopUpInsuranceCredit (credit finish bytes Reload)
open FundBuffer (Source)
open FundChunk (Chunk)
open SweepFeesEligible (load)
open SweepFeesFold (Ready)
open SweepFeesPay (Space)
open SweepFeesPending (SlotsAt)
open SweepFeesPost (Posted)
open GovernEmit (Emits)
open CollectSequence (bind)
open Governance (asBytes)
open SweepFeesPaid (Paid apart offset)
open SweepFeesClear (Cleared outside)
open SweepFeesSweptInput (Sources sizes)
open SweepFeesJournal (Journal outsideLedgers)
open SweepFeesFold (qty)
open SweepFeesTail (Finished tailOp)
open SweepFeesFold (Folded)
open SweepFeesFolded (emit)
open SweepFeesPay (pay)
open SweepFeesSettle (Launch settle shift)
open SweepFeesWire (run)
open SweepFeesFold (fold checked quantity)
open SweepFeesPending (pending counted)
open SweepFeesRun (Eventful allowed)
variable {z post : SvmState}

def untouched (q : Slots) (b : Bundle) (j : Ptr) :=
  apart q j ∧ outsideLedgers q b j ∧ outside q j

structure Written (s t : SvmState) (q : Slots) (b : Bundle) : Prop where
  balances : Balances t q (result b)
  counters : SlotsAt t q (result b)
  frame : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → untouched q b j → t.mem j = s.mem j
  logs : t.logs = (OwnerTriple.logged s (events b)).logs
  calls : ∃ inv request, t.cpiTrace = s.cpiTrace ++ [inv] ∧ t.cpiCalls = s.cpiCalls ++ [request] ∧
    CashCall.Matches request (call b)

theorem balances (head : header rt b) (r : Ready s q b) (space : Space q b) (h : Journal s u q b)
    (c : Cleared u v q b) (log : Emits v post (swept b)) :
    Balances post q (result b) ∧ SlotsAt post q (result b) := by
  have z := h.account head space c
  have lt : v.stackSp.toNat ≤ s.stackSp.toNat := by rw [c.level];have := h.level;omega
  have after {k : Ptr} {d : Bytes} (atV : BytesAt v k d)
      (hi : s.stackSp.toNat ≤ k.toNat) : BytesAt post k d :=
    FundEvent.move atV (fun _ lo _ => log.keep _ (Nat.le_trans lt (Nat.le_trans hi lo)))
  have low := r.src.fees.above
  obtain ⟨_,_,_,_,_,_,_,_,fc,ab,bc,cd,_⟩ := space
  exact ⟨⟨after z.ledger r.ledger.above,after z.fees low,after z.ins r.ins.above,
    after z.vault r.vault.above,after z.source r.source.above⟩,
    after c.slots.c0 (by omega),after c.slots.c1 (by omega),after c.slots.c2 (by omega),
    after c.slots.c3 (by omega)⟩

theorem observed (head : header rt b) (frame : Frame s t 1224)
    (im : Launch t q b) (h : Eventful t post q b) : Written s post q b := by
  obtain ⟨u,log,final⟩ := h.steps
  obtain ⟨a,c,journal,clear,sweptLog⟩ := final.steps
  obtain ⟨ready,_,_⟩ := shift im log
  obtain ⟨values,cs⟩ := balances head ready im.space journal clear sweptLog
  have hi := frame.level
  have depth := log.level
  have level := journal.level
  have clev := clear.level
  refine ⟨values,cs,?_,?_,?_⟩
  · rintro j lo ⟨x,y,z⟩
    exact (sweptLog.keep _ (by rw [clev];omega)).trans ((clear.keep j z).trans
      ((journal.keep head (by omega) ⟨x,y⟩).trans ((log.keep _ (by omega)).trans (frame.keep j lo))))
  · obtain ⟨_,paid,posted⟩ := journal.stored
    have a := frame.trace
    have c := log.trace
    have d := posted.quiet
    have e := clear.trace
    have f := sweptLog.trace
    simp only [traceOf,Prod.mk.injEq,OwnerTriple.logged] at a c d e f
    simp only [OwnerTriple.logged,events,f.2.2.1,e.2.2.1,d.2.2.1,paid.logs,c.2.2.1,a.2.2.1,
      List.map_cons,List.map_nil,List.append_assoc,List.cons_append,List.nil_append]
  · obtain ⟨_,paid,posted⟩ := journal.stored
    obtain ⟨inv,req,tr,calls,hit⟩ := paid.calls
    have a := frame.trace
    have c := log.trace
    have d := posted.quiet
    have e := clear.trace
    have f := sweptLog.trace
    simp only [traceOf,Prod.mk.injEq,OwnerTriple.logged] at a c d e f
    refine ⟨inv,req,?_,?_,hit⟩
    · rw [f.2.2.2.1,e.2.2.2.1,d.2.2.2.1,tr,c.2.2.2.1,a.2.2.2.1]
    · rw [f.2.2.2.2.1,e.2.2.2.2.1,d.2.2.2.2.1,calls,c.2.2.2.2.1,a.2.2.2.2.1]

end Program.SweepFeesEffect
