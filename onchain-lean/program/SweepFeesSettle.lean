import SweepFeesTail

namespace Program.SweepFeesSettle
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

def post (q : Slots) (b : Bundle) :=
  SweepFees.post (dataPtr q.l) (dataPtr q.f) (qty b) (amount b)
def settle (q : Slots) (b : Bundle) : SolanaM Unit := do
  pay q b
  post q b
  tailOp q b

theorem checked (head : header rt b) (ready : Ready s q b) (space : Space q b)
    (im : Input s q b) (counters : SlotsAt s q b) (keys : SweepFeesRule.set rt b)
    (ok : accounting b) (bank : Service s q b) :
    Spec s (settle q b) (token b ∧ bounds b) (fun w => Finished s w q b) := by
  obtain ⟨lw,fw,_⟩ := widths head
  have test : token b ∧ bounds b ↔ SweepFeesPay.paid b ∧
      (lseq b+1 < 2^64 ∧ fseq b+1 < 2^64) ∧ True := by
    simp only [SweepFeesPay.paid,SweepFeesPay.can,bounds,and_true,and_assoc]
  apply FundSpec.Spec.map _ test (fun _ _ post => post)
  apply (SweepFeesPay.checked head ok bank im ready space).seq
  intro t allow out
  have paid := SweepFeesPaid.paid head ready space out
  apply (SweepFeesPost.posted (paid.ledger ready head space) lw fw ok).seq
  intro u fit written
  have full : bounds b := ⟨allow.2.1,allow.2.2,fit⟩
  exact SweepFeesTail.finish head ready space im ⟨t,paid,written⟩ ok full counters keys

structure Launch (s : SvmState) (q : Slots) (b : Bundle) : Prop where
  ready : Ready s q b
  signer : Input s q b
  slots : SlotsAt s q b
  space : Space q b
  room : 712 ≤ s.stackSp.toNat

theorem shift (h : Launch s q b) (log : Folded s t b) :
    Ready t q b ∧ Input t q b ∧ SlotsAt t q b := by
  have room := h.room
  have high := h.signer.high
  have depth := log.level
  have move {p : Ptr} {d : Bytes} (old : Source s p d) : Source t p d :=
    ⟨FundEvent.move old.image (fun _ lo _ => log.keep _ (Nat.le_trans old.above lo)),
      Nat.le_trans (by omega) old.above⟩
  have address {p : Ptr} {k : Key} (a : Address.Stored s p k) : Address.Stored t p k :=
    ⟨Nat.le_trans (by omega) a.above,(move (p:=p) (d:=encode 32 k.toNat) ⟨a.bytes,a.above⟩).image⟩
  have im := h.signer
  have src := h.ready
  refine ⟨⟨⟨move src.src.domain,move src.src.market,move src.src.fees⟩,move src.ledger,
    move src.ins,move src.vault,move src.source,by omega⟩,
    ⟨move im.domain,⟨address im.keys.token,address im.keys.source,address im.keys.mint,
      address im.keys.dest,address im.keys.owner,rfl⟩,im.live,by omega,by omega⟩,?_⟩
  have domain {p : Ptr} {d : Bytes} (old : BytesAt s p d)
      (lo : s.stackSp.toNat ≤ p.toNat) : BytesAt t p d := (move ⟨old,lo⟩).image
  have low := src.src.fees.above
  have sep := h.space
  obtain ⟨_,_,_,_,_,_,_,_,fc,ab,bc,cd,_⟩ := sep
  exact ⟨domain h.slots.c0 (by omega),domain h.slots.c1 (by omega),
    domain h.slots.c2 (by omega),domain h.slots.c3 (by omega)⟩

end Program.SweepFeesSettle
