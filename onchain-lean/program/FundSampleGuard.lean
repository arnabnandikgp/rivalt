import FundSampleStage

namespace Program.FundSampleGuard
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Epoch FundingWire FundSampleData FundSampleFrame FundSampleHost FundSampleFinish FundBuffer FundSampleSpace FundSampleStage

def allowed (start now seq prior : UInt64) :=
  start ≤ now ∧ (seq = 0 ∨ prior < now) ∧ seq ≠ 0xffffffffffffffff

variable {s t : SvmState} {r m a f x i clk : Ptr} {rep terms risk fund prev : Raw}
    {ix : Bytes} {c : RiskWire.Clock} {p : Quotient} {y : Int × Nat} {now : Ptr}

theorem unsigned (clock : now.toBitVec.toInt = c.time) (pos : 0 ≤ c.time) :
    (now.toNat : Int) = c.time ∧ now.toNat < 2^63 := by
  have := now.toNat_lt
  rw [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec] at clock
  omega

theorem increment (seq : UInt64) :
    seq ≠ 0xffffffffffffffff ↔ Transfer.next seq = some (seq+1) := by
  have e : Custody.largest.toNat = 2^64-1 := rfl
  have max : (0xffffffffffffffff:UInt64).toNat = 2^64-1 := rfl
  have n := seq.toNat_lt
  unfold Transfer.next
  split
  · rename_i side
    rw [UInt64.lt_iff_toNat_lt,e] at side
    exact ⟨fun _ => rfl,fun _ => by rw [Ne,← UInt64.toNat_inj,max];omega⟩
  · rename_i side
    rw [UInt64.lt_iff_toNat_lt,e] at side
    have eq : seq = 0xffffffffffffffff := UInt64.toNat_inj.mp (by rw [max];omega)
    simp [eq]

theorem time (h : Input s r m a f x i clk rep terms risk fund prev ix c)
    (fr : Frame s t) (clock : now.toBitVec.toInt = c.time) :
    FundInterval.Timing (FundContext.period fund)
      (FundContext.stop t a - FundContext.period fund) now (config fund)
      (FundContext.start risk fund) c.time :=
  ⟨(FundContext.profile fund).1,(FundContext.profile fund).2,
    ((h.images fr).window h.ready).1,(unsigned clock h.positive).1,(unsigned clock h.positive).2⟩

theorem guard (h : Input s r m a f x i clk rep terms risk fund prev ix c)
    (fr : Frame s t) (clock : now.toBitVec.toInt = c.time)
    (hy : through (config fund) (FundContext.start risk fund) c.time (acc prev) = some y) :
    allowed (FundContext.stop t a - FundContext.period fund) now (t.readU64 (x+50))
      (t.readU64 (x+58)) ↔ Guard c risk fund prev ∧
      Transfer.next (acc prev).seq = some ((acc prev).seq+1) := by
  have tm := time h fr clock
  have im := h.images fr
  have prior := FundIntegral.previous im.acc im.accSize
  have low := tm.lower
  have hi := tm.upper
  rw [allowed,prior.seq,increment,Guard,UInt64.le_iff_toNat_le]
  rw [← and_assoc]
  apply and_congr _ Iff.rfl
  exact and_congr (by omega) (by
    by_cases initial : (acc prev).seq = 0
    · simp [initial]
    · have ok := (FundInterval.host ..).mp hy
      have fields := ok.1
      rw [FundInterval.Admitted,ite_eq_right initial] at fields
      have bound := ((FundInterval.window tm prior.accepted).mpr fields.1).2.1
      have lt := UInt64.le_iff_toNat_le.mp bound
      have top := tm.range
      have stamp := prior.accepted
      rw [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec] at stamp
      have old : ((t.readU64 (x+58)).toNat : Int) = (acc prev).accepted := by omega
      simp only [initial,false_or,UInt64.lt_iff_toNat_lt,← old,← hi,Int.ofNat_lt])

def check (start now seq x : Ptr) : SolanaM Unit := do
  SolanaM.require (start <= now && (seq == 0 || (← loadU64 x 58) < now) &&
    seq != 0xffffffffffffffff) 6031

theorem checked (s t : SvmState) (start now seq x : Ptr) :
    check start now seq x s = .ok () t ↔ allowed start now seq (s.readU64 (x+58)) ∧ t = s := by
  simp only [check,Bind.bind,SolanaM.bind,loadU64,rawLoadU64]
  rw [require_ok_iff]
  simp [allowed,and_assoc]

end Program.FundSampleGuard
