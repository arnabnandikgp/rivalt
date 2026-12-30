import FundSampleGuard

namespace Program.FundSampleCore
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Epoch FundingWire FundSampleData FundSampleFrame FundSampleHost FundSampleFinish FundBuffer FundSampleSpace FundSampleStage FundSampleGuard

def core (r m a f x i q now : Ptr) : SolanaM Unit := do
  let period ← Fund.seconds f
  let start := (← loadU64 a 205)-period
  let seq ← loadU64 x 50
  FundSampleGuard.check start now seq x
  Fund.throughTime x start now period (q+48) 6031
  finish r m a f x i q (seq+1) now

def through (s : SvmState) (a x q now : Ptr) (fund : Raw) :=
  Fund.throughTime x (FundContext.stop s a - FundContext.period fund)
    now (FundContext.period fund) (q+48) 6031

variable {s t u v : SvmState} {r m a f x i clk now : Ptr} {rep terms risk fund prev : Raw}
    {ix : Bytes} {c : RiskWire.Clock} {p : Quotient} {y : Int × Nat} {seq : UInt64}
    (h : Input s r m a f x i clk rep terms risk fund prev ix c)
    (st : Stage s t (buf s) c p) (clock : now.toBitVec.toInt = c.time)

include h st in
theorem run :
    core r m a f x i (buf s) now t = .ok () v ↔
    allowed (FundContext.stop t a-FundContext.period fund) now (t.readU64 (x+50)) (t.readU64 (x+58)) ∧
    ∃ u, through t a x (buf s) now fund t = .ok () u ∧
      finish r m a f x i (buf s) ((acc prev).seq+1) now u = .ok () v := by
  have im := h.images st.frame
  have load := FundContext.seconds im.fund im.fundSize
  have first : ∀ w, FundSampleGuard.check (FundContext.stop t a-FundContext.period fund) now
      (t.readU64 (x+50)) x t = .ok () w ↔
      allowed (FundContext.stop t a-FundContext.period fund) now (t.readU64 (x+50)) (t.readU64 (x+58)) ∧
      w = t := fun w => FundSampleGuard.checked ..
  unfold FundContext.stop at first
  unfold core
  have step {j : Ptr → SolanaM Unit} :
      (Fund.seconds f >>= j) t = j (FundContext.period fund) t := by
    simp only [Bind.bind,SolanaM.bind,load]
  rw [step,FundReport.load,FundReport.load,FundReport.chain _ first,bind_ok_iff,OwnerContext.one]
  rw [← (FundIntegral.previous im.acc im.accSize).seq]
  rfl

include h st clock in
theorem output (out : FundIntegral.Result t u (buf s+48) y) (seq : UInt64) :
    ∃ post, finish r m a f x i (buf s) seq now u = .ok () post ∧
      Effect s post x (updated prev ix seq now p y) (event rep terms risk fund prev ix seq c p y) := by
  obtain ⟨fr,room,lo,fields⟩ := result h st out
  obtain ⟨post,op,done⟩ := FundSampleFinish.run (fr.data h.data) h.pointers fields room lo seq clock
  exact ⟨post,op,fr.finish done⟩

include h st clock in
theorem complete (plan : Plan c risk fund prev ix p y seq) :
    ∃ post, core r m a f x i (buf s) now t = .ok () post ∧
      Effect s post x (updated prev ix seq now p y) (event rep terms risk fund prev ix seq c p y) := by
  have im := h.images st.frame
  obtain ⟨u,op,out⟩ := FundThrough.complete (place h st) (FundIntegral.previous im.acc im.accSize)
    (time h st.frame clock) 6031 plan.2.2.1
  have next := sequence plan.2.2.2
  subst seq
  obtain ⟨post,last,done⟩ := output h st clock out ((acc prev).seq+1)
  have valid := (FundSampleGuard.guard h st.frame clock plan.2.2.1).mpr ⟨plan.2.1,plan.2.2.2⟩
  exact ⟨post,(run h st).mpr ⟨valid,u,op,last⟩,done⟩

include h st clock in
theorem committed (premiumOk : premium (FundFields.decodeDepth risk fund ix) = some p)
    (ok : core r m a f x i (buf s) now t = .ok () v) :
    ∃ y seq, Plan c risk fund prev ix p y seq ∧
      Effect s v x (updated prev ix seq now p y) (event rep terms risk fund prev ix seq c p y) := by
  have im := h.images st.frame
  obtain ⟨pre,u,op,last⟩ := (run h st).mp ok
  obtain ⟨y,hy,out⟩ := FundThrough.committed (place h st) (FundIntegral.previous im.acc im.accSize)
    (time h st.frame clock) op
  obtain ⟨valid,next⟩ := (FundSampleGuard.guard h st.frame clock hy).mp pre
  obtain ⟨post,run,done⟩ := output h st clock out ((acc prev).seq+1)
  rw [last] at run
  cases run
  exact ⟨y,_,⟨premiumOk,valid,hy,next⟩,done⟩

end Program.FundSampleCore
