import SweepFeesClear
import SweepFeesSwept

namespace Program.SweepFeesPaid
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

def apart (q : Slots) (j : Ptr) :=
  ¬inSpanNat (dataPtr q.i+76) 16 j ∧ ¬inSpanNat (dataPtr q.v) 165 j ∧
    ¬inSpanNat (dataPtr q.w) 165 j

structure Paid (s t : SvmState) (q : Slots) (b : Bundle) : Prop
    extends SweepFeesToken.Trace s t b where
  ins : BytesAt t (dataPtr q.i) (result b).i.raw.data
  vault : BytesAt t (dataPtr q.v) (result b).v.raw.data
  source : BytesAt t (dataPtr q.w) (result b).w.raw.data
  level : t.stackSp.toNat + 440 = s.stackSp.toNat
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → apart q j → t.mem j = s.mem j

theorem offset (ready : Ready s q b) (head : header rt b) :
    (dataPtr q.i+76).toNat = (dataPtr q.i).toNat+76 := by
  have len := ready.ins.image.fits
  have size := (widths head).2.2.1
  exact u64_add_ofNat_toNat_noWrap (k:=76) (by omega)

theorem paid (head : header rt b) (ready : Ready s q b) (space : Space q b)
    (out : SweepFeesPay.Output s t q b) : Paid s t q b := by
  obtain ⟨u,ret,chunk⟩ := out.receipt
  obtain ⟨_,_,iv,vk,vl,lw,wk,_⟩ := space
  have off := offset ready head
  have size := (widths head).2.2.1
  have quiet := chunk.write.quiet
  simp only [traceOf,Prod.mk.injEq] at quiet
  obtain ⟨inv,request,trace,calls,hit⟩ := ret.calls
  refine ⟨⟨quiet.2.2.1.trans ret.logs,
      ⟨_,_,quiet.2.2.2.1.trans trace,quiet.2.2.2.2.1.trans calls,hit⟩,ret.signer⟩,
    out.insurance,chunk.keep ret.vault (.inl (by omega)),
    chunk.keep ret.source (.inl (by omega)),by rw [chunk.level];exact ret.level,?_⟩
  rintro j lo ⟨i,v,w⟩
  exact (chunk.frame j i).trans (ret.keep j lo v w)

theorem Paid.ledger (ready : Ready s q b) (head : header rt b) (space : Space q b)
    (h : Paid s t q b) :
    OwnerDual.Both t t (dataPtr q.l) (dataPtr q.f) b.l.raw.data b.f.raw.data := by
  obtain ⟨_,_,iv,vk,vl,lw,wk,wf,_⟩ := space
  have off := offset ready head
  have size := (widths head).2.2.1
  refine OwnerDual.start (FundEvent.move ready.ledger.image ?_)
    (FundEvent.move ready.src.fees.image ?_) (by omega)
  · intro j lo hi
    apply h.keep _ (Nat.le_trans ready.ledger.above lo)
    unfold apart inSpanNat
    omega
  · intro j lo hi
    apply h.keep _ (Nat.le_trans ready.src.fees.above lo)
    unfold apart inSpanNat
    omega

end Program.SweepFeesPaid
