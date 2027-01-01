import AdlPermitAudit

namespace Program.AdlPermitEligibility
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
open AdlPermitLive (Active Clock)
open AdlPermitWitnessed (Ready Exact)
open GovernInput (Frame below compose)
open AdlPermitExposure (eligible equity)
open AdlPermitPrefix (cut readCut)
open CollectSequence (bind)
variable {slot : UInt64} {d : Ptr}

def delta (s : SvmState) := s.stackSp-32
def start (s : SvmState) := {s with stackSp:=delta s}
def verify (q : Slots) (n : Ptr) : SolanaM Unit := do
  let dst ← stackAlloc 32
  AdlPermitWire.verify q n dst

abbrev Valid (s : SvmState) (q : Slots) (rt : Runtime) (slot : UInt64) (msg : Bytes)
    (b : Bundle) (rest : List Row) :=
  scope rt msg b ∧ Exact s q.first rest ∧
    eligible rt slot b.st.raw b.risk.raw b.ip.raw b.l.raw b.r.raw rest

def value (b : Bundle) := encode 16 (-equity b.ip.raw b.risk.raw).toNat

theorem parts (q : Slots) (n : Ptr) (s : SvmState) :
    verify q n s = (do
      AdlPermitAudit.run q n
      AdlPermitWitness.deficit (delta s) (dataPtr q.ip) (dataPtr q.risk) : SolanaM Unit) (start s) := by
  simp only [verify,AdlPermitWire.verify,AdlPermit.eligibility,AdlPermitAudit.run,AdlPermitLive.live,
    GovernRole.assoc]
  rw [bind (show stackAlloc 32 s = .ok (delta s) (start s) by rfl)]

theorem net (pre : Data s q b) (w : Width b)
    (low : d.toNat + 32 ≤ (dataPtr q.ip).toNat) (risk : d.toNat+32 ≤ (dataPtr q.risk).toNat)
    (limits : ActivateBounds.Valid b.risk.raw) (ok : AdlPermitGuard.Approved b.ip.raw) :
    let step := AdlPermitWitness.deficit d (dataPtr q.ip) (dataPtr q.risk) s
    (GovernProof.Success step ↔ equity b.ip.raw b.risk.raw < 0) ∧
    (∀ t, step = .ok () t → AdlPermitNet.Frame s t d ∧ BytesAt t d (value b)) := by
  have i : AdlPermitNet.Images s d (dataPtr q.ip) (dataPtr q.risk)
      (cut b.ip.raw 157) (cut b.risk.raw 243) :=
    ⟨AdlPermitPrefix.bytes pre.ip.bytes 157,AdlPermitPrefix.bytes pre.risk.bytes 243,
      AdlPermitPrefix.length w.ip,AdlPermitPrefix.length w.risk,low,risk⟩
  have cash : TickMemberFunds.test (word (cut b.ip.raw 157) 45) (word (cut b.ip.raw 157) 149) = true := by
    simpa (disch:=decide) only [word,readCut] using ok.2
  have result := AdlPermitNet.deficit i ((AdlPermitPrefix.bounds _).mpr limits)
    (by rw [AdlPermitPrefix.position];exact ok.1) cash
  rw [AdlPermitPrefix.amount] at result
  dsimp only
  rcases result with ⟨t,op,neg,fr,h⟩|⟨t,op,nonneg,_⟩
  · have := pre.ip.bytes.fits
    have bytes := WideMemory.bytes t d (by unfold WideMemory.Fits;omega)
    rw [h] at bytes
    exact ⟨⟨fun _ => neg,fun _ => ⟨_,op⟩⟩,fun u run => by
      rw [op] at run;cases run;exact ⟨fr,bytes⟩⟩
  · simp [op,GovernProof.Success,Int.not_lt.mpr nonneg]

theorem checked (clock : Clock (start s) rt slot) (room : 560 ≤ s.stackSp.toNat)
    (im : Data s q b) (w : Width b) (ix : BytesAt s q.ix msg) (high : s.stackSp.toNat ≤ q.ix.toNat)
    (form : form msg) (acc : Ready s q.pid q.first rt rest) (small : rest.length < 2^64)
    (svc : AdlPermitAudit.Service (start s) q rt b rest) :
    let step := verify q (UInt64.ofNat rest.length) s
    (GovernProof.Success step ↔ Valid s q rt slot msg b rest) ∧
    (∀ t, step = .ok () t → ∃ n, 32 ≤ n ∧ n ≤ 560 ∧ Frame s t n ∧ BytesAt t (delta s) (value b)) := by
  have level : (delta s).toNat+32 = s.stackSp.toNat := TickBacking.stack s 32 (by omega)
  have shift : Frame s (start s) 32 := ⟨level,fun _ _ => rfl,rfl⟩
  have audit := AdlPermitAudit.checked clock (by change 528 ≤ (delta s).toNat;omega) (im.later shift)
    w (OwnerScratch.keepInput ix high (below shift)) (by change (delta s).toNat ≤ _;omega)
    form (AdlPermitWitnessed.later acc shift) small svc
  have combine (t : SvmState) (op : AdlPermitAudit.run q (UInt64.ofNat rest.length) (start s) = .ok () t) :
      let last := AdlPermitWitness.deficit (delta s) (dataPtr q.ip) (dataPtr q.risk) t
      (GovernProof.Success last ↔ equity b.ip.raw b.risk.raw < 0) ∧
      (∀ u, last = .ok () u → ∃ n, 32 ≤ n ∧ n ≤ 560 ∧ Frame s u n ∧ BytesAt u (delta s) (value b)) := by
    obtain ⟨n,cap,fr⟩ := audit.frame t op
    have f := compose shift fr
    have good := audit.iff.mp ⟨_,op⟩
    have proof := net (d:=delta s) (im.later f) w (by rw [level];exact im.ip.above)
      (by rw [level];exact im.risk.above) (AdlPermitLive.consequence good.1 clock).2 good.2.1
    refine ⟨proof.1,?_⟩
    intro u tail
    obtain ⟨frame,bytes⟩ := proof.2 u tail
    exact ⟨32+n,by omega,by omega,⟨by rw [frame.level];exact f.level,
      fun j high => (frame.keep j (.inr (by omega))).trans (f.keep j high),
      frame.quiet.trans f.trace⟩,bytes⟩
  dsimp only
  rw [parts]
  constructor
  · constructor
    · rintro ⟨u,op⟩
      obtain ⟨⟨⟩,t,first,tail⟩ := (bind_ok_iff ..).mp op
      obtain ⟨⟨scope,live⟩,⟨leg,cash⟩,aligned,exactRows,witness⟩ := audit.iff.mp ⟨t,first⟩
      exact ⟨scope,exactRows,live,leg,cash,aligned,witness,(combine _ first).1.mp ⟨_,tail⟩⟩
    · rintro ⟨scope,exactRows,live,leg,cash,aligned,witness,neg⟩
      obtain ⟨t,first⟩ := audit.iff.mpr ⟨⟨scope,live⟩,⟨leg,cash⟩,aligned,exactRows,witness⟩
      obtain ⟨u,last⟩ := (combine _ first).1.mpr neg
      exact ⟨u,(bind_ok_iff ..).mpr ⟨(),t,first,last⟩⟩
  · intro u op
    obtain ⟨⟨⟩,t,first,tail⟩ := (bind_ok_iff ..).mp op
    exact (combine _ first).2 _ tail

end Program.AdlPermitEligibility
