import FundMinimum
import FundFields

namespace Program.FundPremium
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage WideMemory Epoch OwnerEvents FundDepth FundSpec FundScratch FundFields

def scratch (s : SvmState) := s.stackSp-96
def alloc (s : SvmState) := {s with stackSp := scratch s}

def staged (a f ix q : Ptr) : SolanaM Unit := do
  let price ← loadU64 a 135
  let target ← loadU64 f 43
  let lots ← loadU64 ix 96
  let bids ← loadU64 ix 104
  let asks ← loadU64 ix 112
  let bps := (← loadU16 f 53).toUInt64
  SolanaM.require (guardWords (← loadU64 a 143) price target lots bids asks bps) 6029
  let p ← stackAlloc 96
  FundMinimum.depth p q ix target price lots bps

theorem parts (a f ix q : Ptr) : Fund.premium a f ix q = staged a f ix q := by
  simp only [staged,guardWords,FundMinimum.depth,FundMinimum.minimal,FundBook.book,FundBook.ordered,
    FundLimits.limits,FundRate.compute,FundDeviation.choose,GovernRole.assoc,
    WideStep.branch]
  rfl

variable {s t : SvmState} {ap fp i q : Ptr} {a f : Raw} {ix : Bytes}

structure Layout (s : SvmState) (q i : Ptr) : Prop where
  room : 96 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ q.toNat
  above : q.toNat+48 ≤ i.toNat

theorem cells (l : Layout s q i) : FundScratch.Layout (scratch s) q := by
  have room := l.room
  have upper := i.toNat_lt
  have below := l.below
  have above := l.above
  have step : (96:UInt64) ≤ s.stackSp := UInt64.le_iff_toNat_le.mpr room
  unfold scratch
  constructor
  · rw [UInt64.toNat_sub_of_le _ _ step,show (96:UInt64).toNat = 96 by rfl]
    omega
  · omega

theorem quotes (h : Read s ap fp i a f ix) :
    FundBook.Quotes (alloc s) i (decodeDepth a f ix) := by
  have fit := h.instruction.fits
  rw [h.size] at fit
  exact ⟨read64 h.instruction 120 (by rw [h.size];decide),
    read64 h.instruction 128 (by rw [h.size];decide),fit⟩

theorem run (h : Read s ap fp i a f ix) (l : Layout s q i) :
    Spec s (Fund.premium ap fp i q) (Valid (decodeDepth a f ix))
      (fun t => FundRate.Output (alloc s) t q (result (decodeDepth a f ix))) := by
  rw [parts]
  unfold staged
  apply wordThen
  apply wordThen
  apply wordThen
  apply wordThen
  apply wordThen
  have b : loadU16 fp 53 s = .ok (s.readU16 (fp+53)) s := rfl
  apply loadThen b
  apply wordThen
  apply requireThen (FundFields.accepted h)
  intro valid
  have run : stackAlloc 96 s = .ok (scratch s) (alloc s) := rfl
  apply loadThen run
  exact FundMinimum.run (cells l) (quotes h) l.above valid (target h) (low h valid) (lots h) (deviation h)

theorem committed (h : Read s ap fp i a f ix) (l : Layout s q i)
    (ok : Fund.premium ap fp i q s = .ok () t) :
    ∃ r, premium (decodeDepth a f ix) = some r ∧ FundRate.Output (alloc s) t q r := by
  obtain ⟨valid,out⟩ := (run h l).committed ok
  exact ⟨_,(equivalence ..).mpr ⟨valid,rfl⟩,out⟩

theorem complete (h : Read s ap fp i a f ix) (l : Layout s q i) {r : Quotient}
    (ok : premium (decodeDepth a f ix) = some r) :
    ∃ t, Fund.premium ap fp i q s = .ok () t ∧ FundRate.Output (alloc s) t q r := by
  obtain ⟨valid,rfl⟩ := (equivalence ..).mp ok
  obtain ⟨t,op⟩ := (run h l).complete valid
  exact ⟨t,op,((run h l).committed op).2⟩

theorem bounded {x : Depth} {r : Quotient} (ok : premium x = some r) :
    r.ticks.natAbs ≤ 10^21 ∧ r.remainder.natAbs < r.denominator := by
  obtain ⟨valid,rfl⟩ := (equivalence ..).mp ok
  obtain ⟨positive,small,_⟩ := FundDepth.fits valid
  unfold result
  refine ⟨?_,(exactFraction _ _ positive).2⟩
  have upper := Nat.mul_le_mul_left (10^21) small
  have lt : 10^21*distance x < (10^21+1)*mid x := by rw [Nat.add_mul,Nat.one_mul];omega
  have bound := Nat.le_of_lt_succ ((Nat.div_lt_iff_lt_mul positive).mpr lt)
  split <;> simp only [divide,Int.natAbs_tdiv,Int.natAbs_neg,Int.natAbs_natCast] <;> exact bound

end Program.FundPremium
