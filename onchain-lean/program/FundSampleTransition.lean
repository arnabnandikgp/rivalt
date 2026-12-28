import FundSample

namespace Program.FundSampleTransition
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Epoch FundingWire FundSampleData FundSampleFrame FundSampleHost FundSampleFinish FundBuffer FundSampleSpace FundSampleStage

/-! Conditions here start after account lookup. The report must establish
the epoch, deadline and index bounds before the sample can run. -/
structure Inputs (s : SvmState) (r m st a f x i clk : Ptr)
    (rep terms state risk fund prev : Raw) (ix : Bytes) (c : RiskWire.Clock) : Prop where
  data : Data s r m a f x i rep terms risk fund prev ix
  status : BytesAt s st state.data
  statusSize : state.data.length = 51
  count : Wire.read fund.data 63 4 ≤ 32
  pointers : Pointers r m a f x i (buf s)
  clock : ObserveTime.Values s clk c
  top : s.stackSp.toNat ≤ clk.toNat
  size : clk.toNat+40 ≤ 2^64
  room : 536 ≤ s.stackSp.toNat
  positive : 0 ≤ c.time

def step (r m st a f x i clk : Ptr) : SolanaM Unit := do
  Fund.report m st a f x i clk
  Fund.sample r m a f x i clk

variable {s t : SvmState} {r m st a f x i clk : Ptr} {e : Env}
    {rep terms state role risk fund prev z : Raw} {ix log : Bytes}
    (h : Inputs s r m st a f x i clk rep terms state risk fund prev ix e.clock)

include h in
theorem ready (good : FundContext.Ready risk fund prev) :
    Input s r m a f x i clk rep terms risk fund prev ix e.clock :=
  ⟨h.data,h.pointers,h.clock,h.top,h.size,h.room,h.positive,good⟩

include h in
theorem run (t : SvmState) :
    step r m st a f x i clk s = .ok () t ↔
      (FundContext.Ready risk fund prev ∧ FundReportInput.Current terms state risk ∧
        report e.clock risk fund prev ix = true) ∧ Fund.sample r m a f x i clk s = .ok () t := by
  have d := h.data
  have rd : FundReportInput.Inputs s m st a f x i clk terms state risk fund prev ix e.clock :=
    ⟨⟨d.riskImage.image,d.fundImage.image,d.acc.image,d.lenA,d.lenF,d.lenX⟩,d.market.image,
     h.status,d.instruction.image,d.lenM,h.statusSize,d.lenI,h.count,h.clock,h.positive⟩
  unfold step
  apply FundReport.chain
  intro u
  rw [FundReport.checked rd]
  simp only [and_assoc]

include h in
theorem committed (sign : Reporter e.clock rep terms role)
    (ok : step r m st a f x i clk s = .ok () t) :
    FundContext.Ready risk fund prev ∧ ∃ post eventBytes,
      sample e rep terms state role risk fund prev ix = some (post,eventBytes) ∧
      Effect s t x post eventBytes := by
  obtain ⟨⟨good,current,valid⟩,op⟩ := (run h t).mp ok
  obtain ⟨post,eventBytes,result,out⟩ := FundSample.committed (ready h good) op
  exact ⟨good,post,eventBytes,(host e _ _ _ _ _ _ _ _ _ h.clock.now _ _).mpr
    ⟨sign,current,valid,result⟩,out⟩

include h in
theorem complete (good : FundContext.Ready risk fund prev)
    (yes : sample e rep terms state role risk fund prev ix = some (z,log)) :
    Reporter e.clock rep terms role ∧ ∃ t, step r m st a f x i clk s = .ok () t ∧
      Effect s t x z log := by
  obtain ⟨sign,current,valid,p,y,seq,plan,rfl,rfl⟩ :=
    (host e _ _ _ _ _ _ _ _ (FundSample.now s clk) h.clock.now _ _).mp yes
  obtain ⟨t,op,out⟩ := FundSample.complete (ready h good) plan
  exact ⟨sign,t,(run h t).mpr ⟨⟨good,current,valid⟩,op⟩,out⟩

end Program.FundSampleTransition
