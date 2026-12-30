import FundEpochContext

namespace Program.FundEpoch
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk FundEpochContext

def last (k e tmp period stop now : Ptr) (cap : UInt16) : SolanaM Unit := do
  let covered ← loadU32 tmp 16
  let why ← Fund.reason k stop period covered.toUInt64
  FundDecisionWrite.save e k tmp period cap covered stop now why

def staged (f x stop now e : Ptr) : SolanaM Unit := do
  let period ← Fund.seconds f
  let cap ← loadU16 f 51
  let k ← Fund.mark f
  SolanaM.require (now < 0x8000000000000000 && now >= stop) 6032
  let tmp ← stackAlloc 24
  Fund.throughTime x (stop-period) stop period tmp 6032
  last k e tmp period stop now cap

theorem parts (f x stop now e : Ptr) :
    Fund.decideEpoch f x stop now e = staged f x stop now e := by
  have a : e+46+16 = e+62 := by rw [UInt64.add_assoc];rfl
  have b : e+46+32 = e+78 := by rw [UInt64.add_assoc];rfl
  have c : e+46+48 = e+94 := by rw [UInt64.add_assoc];rfl
  have d (v : Ptr) : storeU64 (e+46) 64 v = storeU64 e 110 v := by
    rw [storeU64,storeU64,UInt64.add_assoc];rfl
  have r : e+160+16 = e+176 := by rw [UInt64.add_assoc];rfl
  have z : e+160+32 = e+192 := by rw [UInt64.add_assoc];rfl
  simp only [Fund.decideEpoch,staged,last,FundDecisionWrite.save,FundObservation.save,FundObservation.params,
    FundMarkCopy.save,FundDecision.branch,FundGrace.wait,FundGrace.empty,FundGrace.delay,GovernRole.assoc,a,b,c,d,r,z]
  rfl

abbrev total (a f x : Raw) := FundInterval.total (config f) (int a 205 8) (acc x)

variable {s t : SvmState} {fp xp stop now e : Ptr} {a f x : Raw} {c : RiskWire.Clock}
    {y : Int × Nat} (h : Input s fp xp stop now e a f x c)

include h in
theorem decision (time : int a 205 8 ≤ c.time) (observed : Integrated a f x y)
    (out : FundIntegral.Result (alloc s) t (tmp s) y) :
    Spec t (last (ptr fp f) e (tmp s) (FundContext.period f) stop now (s.readU16 (fp+51)))
      (FundDecision.Allowed f (close a) c.time.toNat y.2)
      (fun u => FundDecisionWrite.Effect t u e a f y) := by
  have info := history h out observed time
  obtain ⟨fr,_⟩ := unchanged h out
  have high := h.high
  have low := h.above
  have im := (fr.source (show FundBuffer.Source s fp f.data from ⟨h.fund,by omega⟩)).image
  have p := FundContext.profile f
  have size := info.span
  have cov : (t.readU32 (tmp s+16)).toUInt64.toNat = y.2 := by rw [UInt32.toNat_toUInt64,out.covered]
  have year := h.window.upper
  have tm := (FundSampleGuard.unsigned h.time (by omega)).1
  have nowEq : now.toNat = c.time.toNat := by omega
  have check := FundReason.checked im h.fs h.count stop (FundContext.period f)
    (t.readU32 (tmp s+16)).toUInt64 h.window.range (by omega) (by omega)
  rw [cov,p.1,closing h] at check
  have read : loadU32 (tmp s) 16 t = .ok (t.readU32 (tmp s+16)) t := rfl
  unfold last
  apply loadThen read
  apply loadThen check
  rw [← nowEq]
  exact FundDecisionWrite.run info

include h in
theorem run :
    Spec s (Fund.decideEpoch fp xp stop now e) (DecisionOk c a f x (total a f x))
      (fun v => FundDecisionWrite.Effect s v e a f (total a f x)) := by
  have cap : loadU16 fp 51 s = .ok (s.readU16 (fp+51)) s := rfl
  have allocStep : stackAlloc 24 s = .ok (tmp s) (alloc s) := rfl
  rw [parts,staged]
  apply loadThen (FundContext.seconds h.fund h.fs)
  apply loadThen cap
  apply loadThen (FundContext.mark h.fund h.fs h.count)
  unfold DecisionOk
  apply requireThen (stamp h)
  intro time
  apply loadThen allocStep
  have pre := FundThrough.run (place h) (previous h) h.window 6032
  have eq : Integrated a f x (total a f x) ↔
      FundInterval.Admitted (config f) (FundContext.start a f) (int a 205 8) (acc x) := by
    rw [Integrated,FundInterval.host,and_iff_left rfl]
  rw [eq]
  apply pre.seq
  intro t yes result
  have frame := (unchanged h result).1
  apply (decision h time (eq.mpr yes) result).map Iff.rfl
  intro u _ out
  refine ⟨out.observed,out.amount,out.ticks,?_,Nat.le_trans out.level frame.level,
    out.quiet.trans frame.quiet⟩
  intro j high clear unmodified
  exact (out.keep j (Nat.le_trans frame.level high) clear unmodified).trans (frame.above _ high)

include h in
theorem committed (ok : Fund.decideEpoch fp xp stop now e s = .ok () t) :
    ∃ z, DecisionOk c a f x z ∧ FundDecisionWrite.Effect s t e a f z :=
  ⟨_,(run h).committed ok⟩

include h in
theorem complete (ok : DecisionOk c a f x y) :
    ∃ t, Fund.decideEpoch fp xp stop now e s = .ok () t ∧ FundDecisionWrite.Effect s t e a f y := by
  have eq : total a f x = y := ((FundInterval.host ..).mp ok.2.1).2
  subst y
  obtain ⟨t,step⟩ := (run h).complete ok
  exact ⟨t,step,((run h).committed step).2⟩

end Program.FundEpoch
