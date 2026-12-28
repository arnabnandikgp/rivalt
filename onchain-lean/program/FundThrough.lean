import FundCoverage

namespace Program.FundThrough
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundSpec FundInterval FundIntegral FundScratch FundWeight

def empty (x out covered fault : Ptr) : SolanaM Unit := do
  SolanaM.require (covered == 0 && (← Wide.zero (x+82))) fault
  Wide.set out 0 0
  storeU32 out 16 0
  return ()

def segment (x lo hi period out fault covered : Ptr) : SolanaM Unit := do
  let last ← loadU64 x 58
  SolanaM.require (lo <= last && last <= hi && hi-last <= 0xffffffff &&
    (← Fund.bounded (x+66)) && covered <= period) fault
  FundCoverage.weighted x out covered (elapsed period last hi) period fault

theorem parts (x lo hi period out fault : Ptr) :
    Fund.throughTime x lo hi period out fault = (do
      let n := (← loadU32 x 98).toUInt64
      if (← loadU64 x 50) == 0 then empty x out n fault
      else segment x lo hi period out fault n) := by rfl

variable {s t : SvmState} {x out lo hi period covered : Ptr}
    {a : Acc} {c : Schedule} {start now : Int}

theorem reset (l : Place s x out) (a0 : Previous s x a) (k : covered.toNat = a.covered) (fault : Ptr) :
    Spec s (empty x out covered fault) (Initial a) (fun t => Result s t out (0,0)) := by
  have fit : Fits out := by have := l.result;unfold Fits;omega
  have pred : (covered == 0 && decide (value s (x+82) = 0)) = true ↔ Initial a := by
    simp only [Initial,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,← UInt64.toNat_inj,
      UInt64.toNat_zero,k,a0.zero]
  obtain ⟨u,set,w⟩ := WideOperation.set s fit 0 0
  obtain ⟨v,op,r⟩ := FundIntegral.write (y := (0,0)) w l.result 0 rfl
  unfold empty
  apply loadThen (WideOperation.zero s (x+82))
  have last := build (F := fun t => Result s t out (0,0)) (op := do
    Wide.set out 0 0
    storeU32 out 16 0
    return ()) ((bind_ok_iff ..).mpr ⟨(),u,set,(bind_ok_iff ..).mpr ⟨(),v,op,rfl⟩⟩) r
  exact (requireThen (err := fault) pred (fun _ => last)).map (by simp) (fun _ _ final => final)

theorem advance (l : Place s x out) (a0 : Previous s x a) (h : Timing period lo hi c start now)
    (k : covered.toNat = a.covered) (fault : Ptr) :
    Spec s (segment x lo hi period out fault covered) (Window c start now a ∧ Room c now a)
      (fun t => Result s t out (a.integral + a.rate * dt c now a,a.covered + dt c now a)) := by
  let last := s.readU64 (x+58)
  have pred : (lo <= last && last <= hi && hi-last <= 0xffffffff &&
      decide ((FundSigned.signed (value s (x+66))).natAbs ≤ 10^21) && covered <= period) = true ↔
      Window c start now a := by
    rw [← window h a0.accepted]
    simp only [Bool.and_eq_true,decide_eq_true_eq,a0.rate,and_assoc,UInt64.le_iff_toNat_le,k,last]
  unfold segment
  apply wordThen
  apply loadThen (FundSigned.bounded s (x+66))
  apply requireThen pred
  intro w
  exact FundCoverage.run l a0 h w k (held h a0.accepted w) fault

theorem run (l : Place s x out) (a0 : Previous s x a) (h : Timing period lo hi c start now)
    (fault : Ptr) :
    Spec s (Fund.throughTime x lo hi period out fault) (Admitted c start now a)
      (fun t => Result s t out (total c now a)) := by
  have load : loadU32 x 98 s = .ok (s.readU32 (x+98)) s := rfl
  have k : (s.readU32 (x+98)).toUInt64.toNat = a.covered := by
    rw [UInt32.toNat_toUInt64,a0.covered]
  rw [parts]
  apply loadThen load
  apply wordThen
  simp only [a0.seq,beq_iff_eq,Admitted,total]
  split
  · exact reset l a0 k fault
  · exact advance l a0 h k fault

theorem committed (l : Place s x out) (a0 : Previous s x a) (h : Timing period lo hi c start now)
    {fault : Ptr} (ok : Fund.throughTime x lo hi period out fault s = .ok () t) :
    ∃ y, through c start now a = some y ∧ Result s t out y := by
  obtain ⟨yes,res⟩ := (run l a0 h fault).committed ok
  exact ⟨_,(host ..).mpr ⟨yes,rfl⟩,res⟩

theorem complete (l : Place s x out) (a0 : Previous s x a) (h : Timing period lo hi c start now)
    (fault : Ptr) {y : Int × Nat} (ok : through c start now a = some y) :
    ∃ t, Fund.throughTime x lo hi period out fault s = .ok () t ∧ Result s t out y := by
  obtain ⟨yes,rfl⟩ := (host ..).mp ok
  obtain ⟨t,op⟩ := (run l a0 h fault).complete yes
  exact ⟨t,op,((run l a0 h fault).committed op).2⟩

end Program.FundThrough
