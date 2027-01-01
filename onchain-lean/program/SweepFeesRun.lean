import SweepFeesSettle

namespace Program.SweepFeesRun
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

def tail (q : Slots) (n x : Ptr) : SolanaM Unit := do
  SweepFees.pay q.d q.i q.mint q.v q.x q.w q.tok x
  SweepFees.post (dataPtr q.l) (dataPtr q.f) n x
  SweepFees.clear q.c0
  SweepFees.clear q.c1
  SweepFees.clear q.c2
  SweepFees.clear q.c3
  SweepFees.swept q.d q.m (dataPtr q.f) (dataPtr q.i) q.v q.w x

theorem parts :
    run q s = .ok () t ↔ ∃ n u, pending q s = .ok n u ∧
      ∃ x v, fold q n u = .ok x v ∧ tail q n x v = .ok () t := by
  have eq : run q = (do
      let n ← pending q
      let x ← fold q n
      tail q n x) := rfl
  rw [eq]
  simp only [bind_ok_iff]

abbrev allowed (b : Bundle) := accounting b ∧ token b ∧ bounds b

/-- The token service is required only after a successful fee fold.
All guards up to this point remain obligations of the implementation. -/
def Bank (s : SvmState) (q : Slots) (b : Bundle) :=
  ∀ t, accounting b → emit q (qty b) s = .ok () t → Service t q b

structure Eventful (s t : SvmState) (q : Slots) (b : Bundle) : Prop where
  steps : ∃ u, Folded s u b ∧ Finished u t q b

variable (head : header rt b) (keys : SweepFeesRule.set rt b) (im : Launch s q b)
include head keys im

theorem dispatch :
    run q s = .ok () t ↔ accounting b ∧
      ∃ u, emit q (qty b) s = .ok () u ∧ settle q b u = .ok () t := by
  rw [parts]
  constructor
  · rintro ⟨n,_,read,x,v,ok,post⟩
    obtain ⟨eq,rfl⟩ := (counted im.slots keys).mp read
    obtain ⟨yes,rfl,log⟩ := (checked head im.ready eq).mp ok
    have same := UInt64.toNat_inj.mp (eq.trans (quantity yes).symm)
    subst n
    exact ⟨yes,v,log,post⟩
  · rintro ⟨yes,u,log,post⟩
    exact ⟨_,_,(counted im.slots keys).mpr ⟨quantity yes,rfl⟩,_,_,
      (checked head im.ready (quantity yes)).mpr ⟨yes,rfl,log⟩,post⟩

theorem receipt (bank : Bank s q b) :
    Spec s (run q) (allowed b) (fun t => Eventful s t q b) := by
  have next (u : SvmState) (ok : accounting b) (log : emit q (qty b) s = .ok () u) :
      Folded s u b ∧ Spec u (settle q b) (token b ∧ bounds b) (fun w => Finished u w q b) := by
    have first := SweepFeesFold.emitted head im.ready ok log
    obtain ⟨ready,input,slots⟩ := shift im first
    exact ⟨first,SweepFeesSettle.checked head ready im.space input slots keys ok (bank u ok log)⟩
  constructor
  · rintro ⟨ok,allow⟩
    obtain ⟨u,log,_⟩ := SweepFeesFolded.logged head im.ready.src (qty b) im.ready.room
    obtain ⟨z,run⟩ := (next u ok log).2.complete allow
    exact ⟨_,(dispatch head keys im).mpr ⟨ok,u,log,run⟩⟩
  · intro z run
    obtain ⟨ok,u,log,op⟩ := (dispatch head keys im).mp run
    obtain ⟨first,step⟩ := next u ok log
    obtain ⟨yes,finish⟩ := step.committed op
    exact ⟨⟨ok,yes⟩,⟨u,first,finish⟩⟩

end Program.SweepFeesRun
