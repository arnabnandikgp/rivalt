import FundSampleCore

namespace Program.FundSample
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Epoch FundingWire FundSampleData FundSampleFrame FundSampleHost FundSampleFinish FundBuffer FundSampleSpace FundSampleStage

/-! Tie premium, clock read, checked increment, time integration, record and event
to the source sampling operation. The entry validates authority separately. -/
def staged (r m a f x i clk : Ptr) : SolanaM Unit := do
  let q ← stackAlloc 80
  Fund.premium a f i q
  let now ← loadU64 clk 32
  storeU64 q 72 (← loadU64 clk 0)
  FundSampleCore.core r m a f x i q now

theorem parts (r m a f x i clk : Ptr) :
    Fund.sample r m a f x i clk = staged r m a f x i clk := by
  simp only [Fund.sample,staged,FundSampleCore.core,FundSampleGuard.check,FundSampleFinish.finish,
    FundSampleWrite.write,GovernRole.assoc]

variable {s t : SvmState} {r m a f x i clk : Ptr} {rep terms risk fund prev z : Raw}
    {ix log : Bytes} {c : RiskWire.Clock} {p : Quotient} {y : Int × Nat} {seq : UInt64}
    (h : Input s r m a f x i clk rep terms risk fund prev ix c)

def now (s : SvmState) (clk : Ptr) := s.readU64 (clk+32)

theorem store (s : SvmState) (clk q : Ptr) (k : Unit → SolanaM Unit) :
    (storeU64 q 72 (s.readU64 clk) >>= k) s = k () (saved s clk q) := rfl

theorem splitOp (s t : SvmState) (clk : Ptr) (op : Ptr → SolanaM Unit)
    (k : Ptr → UInt64 → SolanaM Unit) :
    (do
      let q ← stackAlloc 80
      op q
      let time ← loadU64 clk 32
      storeU64 q 72 (← loadU64 clk 0)
      k q time) s = .ok () t ↔
      ∃ u, op (buf s) (alloc s) = .ok () u ∧
        k (buf s) (now u clk) (saved u clk (buf s)) = .ok () t := by
  have start (g : Ptr → SolanaM Unit) : (stackAlloc 80 >>= g) s = g (buf s) (alloc s) := rfl
  rw [start,bind_ok_iff,OwnerContext.one]
  simp only [FundReport.load,UInt64.add_zero,store,now]

theorem run (s t : SvmState) (r m a f x i clk : Ptr) :
    Fund.sample r m a f x i clk s = .ok () t ↔
    ∃ u, Fund.premium a f i (buf s) (alloc s) = .ok () u ∧
      FundSampleCore.core r m a f x i (buf s) (now u clk) (saved u clk (buf s)) = .ok () t := by
  rw [parts]
  exact splitOp s t clk (Fund.premium a f i) (FundSampleCore.core r m a f x i)

include h in
theorem stamp {u : SvmState}
    (op : FundRate.Output (FundPremium.alloc (alloc s)) u (buf s) p) : now u clk = now s clk := by
  have top := h.top
  have room := h.size
  have above := h.space.1
  have pos : (clk+32).toNat = clk.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  exact op.tail.word (p := clk+32) (by omega) (by omega)

include h in
theorem complete (plan : Plan c risk fund prev ix p y seq) :
    ∃ post, Fund.sample r m a f x i clk s = .ok () post ∧
      Effect s post x (updated prev ix seq (now s clk) p y)
        (event rep terms risk fund prev ix seq c p y) := by
  obtain ⟨v,op,rate⟩ := FundPremium.complete h.read h.region plan.1
  obtain ⟨time,st⟩ := save h rate
  obtain ⟨post,last,res⟩ := FundSampleCore.complete h st (now := now v clk) time plan
  rw [stamp h rate] at res
  exact ⟨post,(run ..).mpr ⟨v,op,last⟩,res⟩

include h in
theorem committed (ok : Fund.sample r m a f x i clk s = .ok () t) :
    ∃ z log, Predicted c rep terms risk fund prev ix (now s clk) z log ∧ Effect s t x z log := by
  obtain ⟨v,op,last⟩ := (run ..).mp ok
  obtain ⟨p,valid,rate⟩ := FundPremium.committed h.read h.region op
  obtain ⟨time,st⟩ := save h rate
  obtain ⟨y,seq,plan,res⟩ := FundSampleCore.committed h st (now := now v clk) time valid last
  rw [stamp h rate] at res
  exact ⟨_,_,⟨p,y,seq,plan,rfl,rfl⟩,res⟩

include h in
theorem accepted :
    (∃ t, Fund.sample r m a f x i clk s = .ok () t) ↔
      ∃ z log, Predicted c rep terms risk fund prev ix (now s clk) z log := by
  constructor
  · rintro ⟨t,op⟩
    obtain ⟨z,log,spec,_⟩ := committed h op
    exact ⟨z,log,spec⟩
  · rintro ⟨_,_,p,y,seq,plan,rfl,rfl⟩
    obtain ⟨post,op,_⟩ := complete h plan
    exact ⟨post,op⟩

end Program.FundSample
