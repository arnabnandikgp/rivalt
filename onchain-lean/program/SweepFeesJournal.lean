import SweepFeesPaid

namespace Program.SweepFeesJournal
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

def outsideLedgers (q : Slots) (b : Bundle) (j : Ptr) :=
  ¬inSpanNat (dataPtr q.l) b.l.raw.data.length j ∧ ¬inSpanNat (dataPtr q.f) b.f.raw.data.length j

structure Journal (s u : SvmState) (q : Slots) (b : Bundle) : Prop where
  stored : ∃ t, Paid s t q b ∧ Posted t u (dataPtr q.l) (dataPtr q.f) b

variable {k : Ptr} {data : Bytes}

theorem postedKeep (head : header rt b) (post : Posted t u (dataPtr q.l) (dataPtr q.f) b)
    {j : Ptr} (sep : outsideLedgers q b j) : u.mem j = t.mem j := by
  obtain ⟨lw,fw,_⟩ := widths head
  exact post.frame _ (by rw [SweepFeesLedger.debitLive lw];exact sep.1)
    (by rw [SweepFeesLedger.laneLive fw];exact sep.2)

theorem Journal.keep (h : Journal s u q b) (head : header rt b) {j : Ptr}
    (lo : s.stackSp.toNat ≤ j.toNat) (sep : apart q j ∧ outsideLedgers q b j) :
    u.mem j = s.mem j := by
  obtain ⟨_,pay,post⟩ := h.stored
  exact (postedKeep head post sep.2).trans (pay.keep _ lo sep.1)

theorem Journal.level (h : Journal s u q b) : u.stackSp.toNat + 440 = s.stackSp.toNat := by
  obtain ⟨_,pay,post⟩ := h.stored
  rw [post.level];exact pay.level

theorem Journal.counters (h : Journal s u q b) (head : header rt b) (ready : Ready s q b)
    (space : Space q b) (im : SlotsAt s q b) : SlotsAt u q b := by
  have off := offset ready head
  have low := ready.src.fees.above
  have iw := (widths head).2.2.1
  obtain ⟨_,_,iv,vk,vl,lw,wk,wf,fc,ab,bc,cd,_⟩ := space
  have same {p : Ptr} {d : Bytes} (x : BytesAt s p d) (hi : (dataPtr q.c0).toNat ≤ p.toNat) :
      BytesAt u p d := by
    apply FundEvent.move x
    intro j lo _
    apply h.keep head (by omega)
    unfold apart outsideLedgers inSpanNat
    omega
  exact ⟨same im.c0 (by omega),same im.c1 (by omega),same im.c2 (by omega),same im.c3 (by omega)⟩

theorem Journal.account (h : Journal s u q b) (head : header rt b) (space : Space q b)
    (later : Cleared u v q b) : Balances v q (result b) := by
  have links := space
  obtain ⟨_,_,iv,vk,vl,lw,wk,wf,fc,_,_,_,_⟩ := links
  obtain ⟨lw',fw',_,_,_⟩ := widths head
  obtain ⟨t,pay,post⟩ := h.stored
  have lift {p : Ptr} {d : Bytes} (x : BytesAt t p d)
      (sep : ∀ j : Ptr, p.toNat ≤ j.toNat → j.toNat < p.toNat+d.length → outsideLedgers q b j) :
      BytesAt u p d := FundEvent.move x (fun j lo hi => postedKeep head post (sep j lo hi))
  have il : (result b).i.raw.data.length = b.i.raw.data.length := by
    have iw := (widths head).2.2.1
    have h : 92 ≤ b.ins.ins.raw.data.length := iw
    change (TopUpInsuranceRule.insurance b.ins (amount b)).length = _
    rw [TopUpInsuranceRule.insurance,length64 _ _ _ (by rw [length64 _ _ _ (by omega)];omega),
      length64 _ _ _ (by omega)]
    rfl
  have vs := (sizes head).2.2.1
  have ws := (sizes head).2.2.2
  refine ⟨later.prior (y:=debit b) space post.left (by rw [SweepFeesLedger.debitLive lw'];omega),
    later.prior (y:=classified b) space post.right (by rw [SweepFeesLedger.laneLive fw'];omega),
    later.prior space (lift pay.ins ?_) (by omega),later.prior space (lift pay.vault ?_) (by omega),
    later.prior space (lift pay.source ?_) (by omega)⟩
  all_goals intro j lo hi;unfold outsideLedgers inSpanNat;omega

end Program.SweepFeesJournal
