import DefaultPendingAudit

namespace Program.DefaultPendingValue
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open AdlPermitFields (Data Width)
open AdlPermitWitnessed (Ready Exact)
open AdlPermitExposure (aligned equity)
open GovernInput (Frame below compose)
open AdlPermitEligibility (delta value)
open AdlPermitLive (stamp ptr Clock)
open DefaultPendingAudit (Service)
variable {slot : UInt64}

def finish (q : Slots) (n d : Ptr) : SolanaM Unit := do
  DefaultPendingAudit.run q n
  AdlPermitWitness.deficit d (dataPtr q.ip) (dataPtr q.risk)

abbrev Debt (rt : Runtime) (b : Bundle) (rest : List Row) :=
  AdlPermitGuard.Approved b.ip.raw ∧ aligned b.r.raw b.l.raw ∧
    DefaultPendingWitnessed.prior rt b.ip.raw b.l.raw b.r.raw rest = true ∧
    equity b.ip.raw b.risk.raw < 0

theorem checked (clock : Clock s rt slot) (room : 528 ≤ s.stackSp.toNat)
    (im : Data s q b) (w : Width b) (acc : Ready s q.pid q.first rt rest)
    (small : rest.length < 2^64) (svc : Service (stamp s) q rt b rest)
    (limits : ActivateBounds.Valid b.risk.raw)
    (space : s.stackSp.toNat+32 ≤ (dataPtr q.ip).toNat ∧
      s.stackSp.toNat+32 ≤ (dataPtr q.risk).toNat) :
    let step := finish q (UInt64.ofNat rest.length) s.stackSp (stamp s)
    (GovernProof.Success step ↔ Exact s q.first rest ∧ Debt rt b rest) ∧
    (∀ u, step = .ok () u → ∃ n, 40 ≤ n ∧ n ≤ 528 ∧
      ∃ t, Frame (stamp s) t (n-40) ∧ AdlPermitNet.Frame t u s.stackSp ∧
      BytesAt u s.stackSp (value b) ∧ BytesAt u (ptr s) (encode 8 slot.toNat)) := by
  obtain ⟨_,shift,values⟩ := AdlPermitLive.readClock clock (by omega)
  have level := shift.level
  have atSlot : (stamp s).readU64 (ptr s) = slot := UInt64.toNat_inj.mp values.slot
  have here : (stamp s).stackSp = ptr s := rfl
  have kept : BytesAt (stamp s) (ptr s) (encode 8 slot.toNat) := by
    refine ⟨by rw [Wire.width,←here];have := s.stackSp.toNat_lt;omega,Output.word64 (congrArg UInt64.toNat atSlot)⟩
  have audit := DefaultPendingAudit.checked (by omega) (im.later shift) w
    (AdlPermitWitnessed.later acc shift) small svc
  have combine (t : SvmState)
      (op : DefaultPendingAudit.run q (UInt64.ofNat rest.length) (stamp s) = .ok () t) :
      let last := AdlPermitWitness.deficit s.stackSp (dataPtr q.ip) (dataPtr q.risk) t
      (GovernProof.Success last ↔ equity b.ip.raw b.risk.raw < 0) ∧
      (∀ u, last = .ok () u → ∃ n, n ≤ 488 ∧ Frame (stamp s) t n ∧
        AdlPermitNet.Frame t u s.stackSp ∧ BytesAt u s.stackSp (value b) ∧
        BytesAt u (ptr s) (encode 8 slot.toNat)) := by
    obtain ⟨n,cap,fr⟩ := audit.frame t op
    have good := audit.iff.mp ⟨_,op⟩
    have proof := AdlPermitEligibility.net (d:=s.stackSp) (im.later (compose shift fr))
      w space.1 space.2 limits good.1
    refine ⟨proof.1,?_⟩
    intro u tail
    obtain ⟨frame,bytes⟩ := proof.2 u tail
    refine ⟨n,cap,fr,frame,bytes,FundEvent.move (OwnerScratch.keepInput kept (by rw [here];exact Nat.le_refl _) (below fr)) ?_⟩
    intro j lo hi
    rw [Wire.width,←here] at hi
    exact frame.keep j (.inl (by omega))
  have eq : Exact (stamp s) q.first rest ↔ Exact s q.first rest := by
    unfold Exact
    rw [shift.keep _ acc.1]
  dsimp only
  unfold finish
  constructor
  · constructor
    · rintro ⟨u,op⟩
      obtain ⟨⟨⟩,t,first,tail⟩ := (bind_ok_iff ..).mp op
      obtain ⟨ok,align,fresh,witness⟩ := audit.iff.mp ⟨t,first⟩
      exact ⟨eq.mp fresh,ok,align,witness,(combine _ first).1.mp ⟨_,tail⟩⟩
    · rintro ⟨fresh,ok,align,witness,neg⟩
      obtain ⟨t,first⟩ := audit.iff.mpr ⟨ok,align,eq.mpr fresh,witness⟩
      obtain ⟨u,last⟩ := (combine _ first).1.mpr neg
      exact ⟨u,(bind_ok_iff ..).mpr ⟨(),t,first,last⟩⟩
  · intro u op
    obtain ⟨⟨⟩,t,first,tail⟩ := (bind_ok_iff ..).mp op
    obtain ⟨n,cap,a,b,m,c⟩ := (combine _ first).2 _ tail
    exact ⟨n+40,by omega,by omega,t,by rw [Nat.add_sub_cancel];exact a,b,m,c⟩

end Program.DefaultPendingValue
