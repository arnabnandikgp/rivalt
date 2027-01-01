import SweepFeesJournal

namespace Program.SweepFeesTail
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

variable (head : header rt b) (ready : Ready s q b) (space : Space q b)
    (im : Input s q b) (h : Journal s u q b) (later : Cleared u v q b)
include head ready space im h later

set_option maxHeartbeats 800000 in
theorem sources : Sources v q b := by
  have acc := h.account head space later
  have off := offset ready head
  have iw := (widths head).2.2.1
  have stay := space
  obtain ⟨dm,mi,iv,vk,vl,lw,wk,wf,fc,_⟩ := stay
  have level : v.stackSp.toNat ≤ s.stackSp.toNat := by rw [later.level];have := h.level;omega
  have earlier {k : Ptr} {x : Bytes} (src : Source s k x)
      (doneAt : k.toNat+x.length ≤ (dataPtr q.c0).toNat)
      (other : ∀ j : Ptr, k.toNat ≤ j.toNat → j.toNat < k.toNat+x.length →
        apart q j ∧ outsideLedgers q b j) : Source v k x :=
    ⟨later.prior space (FundEvent.move src.image
      (fun j lo hi => h.keep head (Nat.le_trans src.above lo) (other j lo hi))) doneAt,
      Nat.le_trans level src.above⟩
  have dst : Source s (keyPtr q.v) (asBytes b.v.raw.account.key) :=
    ⟨im.keys.dest.bytes,im.keys.dest.above⟩
  have src : Source s (keyPtr q.w) (asBytes b.w.raw.account.key) :=
    ⟨im.keys.source.bytes,im.keys.source.above⟩
  refine ⟨earlier ready.src.domain (by rw [asBytes,width];omega) ?_,
    earlier ready.src.market (by omega) ?_,
    ⟨acc.fees,Nat.le_trans level ready.src.fees.above⟩,
    ⟨acc.ins,Nat.le_trans level ready.ins.above⟩,
    earlier dst (by rw [asBytes,width];omega) ?_,earlier src (by rw [asBytes,width];omega) ?_,
    ⟨acc.source,Nat.le_trans level ready.source.above⟩,
    ⟨acc.vault,Nat.le_trans level ready.vault.above⟩⟩
  all_goals
    intro j lo hi
    try rw [asBytes,width] at hi
    unfold apart outsideLedgers inSpanNat
    omega

def tailOp (q : Slots) (b : Bundle) : SolanaM Unit := do
  SweepFees.clear q.c0
  SweepFees.clear q.c1
  SweepFees.clear q.c2
  SweepFees.clear q.c3
  SweepFeesSwept.emit q b

omit head ready space im h later in
theorem parts :
    tailOp q b = (do SweepFeesClear.all q;SweepFeesSwept.emit q b) := by
  simp only [tailOp,SweepFeesClear.all,GovernRole.assoc]

structure Finished (s w : SvmState) (q : Slots) (b : Bundle) : Prop where
  steps : ∃ u v, Journal s u q b ∧ Cleared u v q b ∧ Emits v w (swept b)

omit later in
theorem finish (ok : accounting b) (fit : bounds b) (counters : SlotsAt s q b)
    (keys : SweepFeesRule.set rt b) : Spec u (tailOp q b) True (fun w => Finished s w q b) := by
  obtain ⟨v,clear,afterClear⟩ := SweepFeesClear.run (h.counters head ready space counters) space keys
  have src := sources head ready space im h afterClear
  have room : 184 ≤ v.stackSp.toNat := by
    rw [afterClear.level]
    have := im.room
    have := h.level
    omega
  obtain ⟨w,op,emit⟩ := SweepFeesSwept.logged head src ok fit room
  exact FundSpec.build (t:=w) (by rw [parts,bind clear];exact op) ⟨u,v,h,afterClear,emit⟩

end Program.SweepFeesTail
