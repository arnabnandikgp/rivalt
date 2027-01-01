import SweepFeesPay
import SweepFeesPost

namespace Program.SweepFeesClear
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

def outside (q : Slots) (j : Ptr) :=
  ¬inSpanNat (dataPtr q.c0) 59 j ∧ ¬inSpanNat (dataPtr q.c1) 59 j ∧
  ¬inSpanNat (dataPtr q.c2) 59 j ∧ ¬inSpanNat (dataPtr q.c3) 59 j

def all (q : Slots) : SolanaM Unit := do
  SweepFees.clear q.c0
  SweepFees.clear q.c1
  SweepFees.clear q.c2
  SweepFees.clear q.c3

structure Cleared (s t : SvmState) (q : Slots) (b : Bundle) : Prop where
  slots : SlotsAt t q (result b)
  level : t.stackSp = s.stackSp
  trace : traceOf t = traceOf s
  keep : ∀ j : Ptr, outside q j → t.mem j = s.mem j

theorem run (im : SlotsAt s q b) (space : Space q b) (keys : SweepFeesRule.set rt b) :
    ∃ t, all q s = .ok () t ∧ Cleared s t q b := by
  obtain ⟨_,_,_,_,_,_,_,_,_,ab,bc,cd,_⟩ := space
  obtain ⟨k0,k1,k2,k3⟩ := keys
  obtain ⟨s0,op0,x0,l0,w0⟩ := SweepFeesWrite.clear im.c0 k0.2.2.2.1
  have v1_0 := CreateStore.preserved x0 im.c1 (.inl (by omega))
  have v2_0 := CreateStore.preserved x0 im.c2 (.inl (by omega))
  have v3_0 := CreateStore.preserved x0 im.c3 (.inl (by omega))
  obtain ⟨s1,op1,x1,l1,w1⟩ := SweepFeesWrite.clear v1_0 k1.2.2.2.1
  have v0_1 := CreateStore.preserved x1 x0.data (.inr (by omega))
  have v2_1 := CreateStore.preserved x1 v2_0 (.inl (by omega))
  have v3_1 := CreateStore.preserved x1 v3_0 (.inl (by omega))
  obtain ⟨s2,op2,x2,l2,w2⟩ := SweepFeesWrite.clear v2_1 k2.2.2.2.1
  have v0_2 := CreateStore.preserved x2 v0_1 (.inr (by omega))
  have v1_2 := CreateStore.preserved x2 x1.data (.inr (by omega))
  have v3_2 := CreateStore.preserved x2 v3_1 (.inl (by omega))
  obtain ⟨s3,op3,x3,l3,w3⟩ := SweepFeesWrite.clear v3_2 k3.2.2.2.1
  have v0_3 := CreateStore.preserved x3 v0_2 (.inr (by omega))
  have v1_3 := CreateStore.preserved x3 v1_2 (.inr (by omega))
  have v2_3 := CreateStore.preserved x3 x2.data (.inr (by omega))
  refine ⟨s3,?_,⟨v0_3,v1_3,v2_3,x3.data⟩,by rw [l3,l2,l1,l0],?_,?_⟩
  · rw [all,bind op0,bind op1,bind op2,op3]
  · rw [x3.quiet,x2.quiet,x1.quiet,x0.quiet]
  · rintro j ⟨a,c,d,e⟩
    rw [x3.frame _ (by rw [w3];exact e),x2.frame _ (by rw [w2];exact d),
      x1.frame _ (by rw [w1];exact c),x0.frame _ (by rw [w0];exact a)]

theorem Cleared.prior {k : Ptr} {y : Bytes} (h : Cleared s t q b)
    (space : Space q b) (im : BytesAt s k y) (fit : k.toNat+y.length ≤ (dataPtr q.c0).toNat) :
    BytesAt t k y := by
  obtain ⟨_,_,_,_,_,_,_,_,_,ab,bc,cd,_⟩ := space
  apply FundEvent.move im
  intro j _ hi
  apply h.keep
  unfold outside inSpanNat
  omega

end Program.SweepFeesClear
