import FundCloseStage

namespace Program.FundFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk FundEvent FundEventBody FundLedger FundClose FundCloseInput

def timed (mp ap fp xp old : Ptr) : SolanaM Unit := do
  let clock ← stackAlloc 40
  Owner.check ((← getClock clock) == 0)
  FundCloseStage.stage mp ap fp xp old clock

def checkEpoch (mp ap fp xp old : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 ap 197) == old) 6031
  timed mp ap fp xp old

def Valid (c : RiskWire.Clock) (a f x : Raw) (requested : Nat) :=
  FundContext.Ready a f x ∧ requested = epoch a ∧ CanClose c a f x (FundEpoch.total a f x)

def output (c : RiskWire.Clock) (m a f x : Raw) :=
  result c m a f x (FundEpoch.total a f x) (FundRisk.seq a)

theorem parts (mp ap fp xp old : Ptr) :
    Fund.finish mp ap fp xp old = (do Fund.context ap fp xp;checkEpoch mp ap fp xp old) := by
  simp only [Fund.finish,checkEpoch,timed,FundCloseStage.stage,FundHeader.write,
    FundHeaderData.beginEvent,closeOp,FundIndex.update,FundRoll.roll,FundFinalizeWrite.save,
    FundReset.save,FundRisk.update,FundRiskWrite.save,GovernRole.assoc]

variable {s : SvmState} {mp ap fp xp old : Ptr} {m a f x : Raw} {c : RiskWire.Clock}
    {requested : Nat} {out : Final}

theorem host (cfg : FundConfig.Valid f) :
    (FundContext.Ready a f x ∧ finish c m a f x requested = some out) ↔
      Valid c a f x requested ∧ output c m a f x = out := by
  constructor
  · rintro ⟨ready,yes⟩
    obtain ⟨y,v,⟨eq,ok,idx,limit,inc,step⟩,post⟩ := (FundFinalHost.host ready cfg m out).mp yes
    have total : FundEpoch.total a f x = y := ((FundInterval.host ..).mp ok.2.1).2
    obtain rfl := FundRisk.unique step
    subst y
    exact ⟨⟨ready,eq,ok,idx,⟨limit,inc⟩,step⟩,post⟩
  · rintro ⟨⟨ready,eq,ok,idx,⟨limit,inc⟩,step⟩,rfl⟩
    exact ⟨ready,(FundFinalHost.host ready cfg m _).mpr
      ⟨_,_,⟨eq,ok,idx,limit,inc,step⟩,rfl⟩⟩

theorem timedRun (h : Input s mp ap fp xp m a f x c) (ready : FundContext.Ready a f x)
    (eq : old.toNat = epoch a) :
    Spec s (timed mp ap fp xp old) (CanClose c a f x (FundEpoch.total a f x))
      (fun t => Effect s t s.stackSp.toNat ap fp xp (output c m a f x)) := by
  have op : timed mp ap fp xp old s = FundCloseStage.stage mp ap fp xp old (clk s) (stamp s) :=
    FundSampleRoute.readThen (FundCloseStage.stage mp ap fp xp old) (FundCloseInput.read h).1
  have tail := FundCloseStage.run h ready eq
  exact ⟨fun yes => by rw [op];exact tail.complete yes,fun ok => tail.committed (op.symm.trans ok)⟩

theorem run (h : Input s mp ap fp xp m a f x c) (old : Ptr) :
    Spec s (Fund.finish mp ap fp xp old) (Valid c a f x old.toNat)
      (fun t => Effect s t s.stackSp.toNat ap fp xp (output c m a f x)) := by
  have first : Spec s (Fund.context ap fp xp) (FundContext.Ready a f x) (fun t => t = s) :=
    ⟨fun yes => ⟨s,(FundContext.checked h.data s).mpr ⟨yes,rfl⟩⟩,
      fun ok => (FundContext.checked h.data _).mp ok⟩
  have v : (s.readU64 (ap+197)).toNat = epoch a :=
    read64 h.data.risk 197 (by rw [h.data.riskSize];decide)
  have guard : (s.readU64 (ap+197) == old) = true ↔ old.toNat = epoch a := by
    rw [beq_iff_eq,← UInt64.toNat_inj,v,eq_comm]
  rw [parts,Valid]
  apply first.seq
  rintro _ ready rfl
  unfold checkEpoch
  apply wordThen (p := ap) (i := 197)
  exact requireThen guard (timedRun h ready)

end Program.FundFinish
