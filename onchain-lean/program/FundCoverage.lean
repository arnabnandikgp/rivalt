import FundWeight

namespace Program.FundCoverage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundSpec FundInterval FundIntegral FundScratch FundWeight

def weighted (x out covered duration period fault : Ptr) : SolanaM Unit := do
  let p ← stackAlloc 32
  Wide.scale p
  Wide.times p p covered
  Wide.abs (p+16) (x+82)
  SolanaM.require (!(← Wide.less p (p+16)) && covered+duration <= period) fault
  applyRate p x out covered duration

variable {s : SvmState} {x out lo hi period covered duration : Ptr}
    {a : Acc} {c : Schedule} {start now : Int}

theorem durationBound (h : Timing period lo hi c start now)
    (w : Window c start now a) : a.covered+dt c now a ≤ 3660 := by
  have f := h.profile
  have n := w.2.2.2.2
  unfold dt
  omega

theorem run (l : Place s x out) (a0 : Previous s x a) (h : Timing period lo hi c start now)
    (w : Window c start now a) (k : covered.toNat = a.covered)
    (d : duration.toNat = dt c now a) (fault : Ptr) :
    Spec s (weighted x out covered duration period fault) (Room c now a)
      (fun t => Result s t out (a.integral + a.rate * dt c now a,a.covered+dt c now a)) := by
  have pos := l.pos
  have sec := h.seconds
  have bound := durationBound h w
  have sum : (covered+duration).toNat = a.covered+dt c now a := by
    rw [UInt64.toNat_add,k,d,Nat.mod_eq_of_lt (by omega)]
  have cast : (covered+duration).toUInt32.toNat = a.covered+dt c now a := by
    rw [UInt64.toNat_toUInt32,sum,Nat.mod_eq_of_lt (by omega)]
  have first : stackAlloc 32 s = .ok (scratch s) (alloc s) := rfl
  have base : Live s (alloc s) := ⟨fun _ _ => rfl,rfl,rfl⟩
  obtain ⟨u,scale,b⟩ := FundRate.scale (alloc s) l.fit
  obtain ⟨v,mul,m⟩ := WideOperation.times u l.fit (scratch s) covered
  rw [b.eq,k,Nat.mod_eq_of_lt (by omega : 10^21*a.covered < 2^128)] at m
  have after := base.thenTail (stored (b.append m) (by omega))
  obtain ⟨z,mag,e⟩ := FundSigned.absolute v l.other (x+82)
  have eq : FundSigned.signed (value v (x+82)) = a.integral := by
    rw [(after.previous l a0).2,← a0.integralWord,a0.integral]
  rw [eq] at e
  have max : value z (scratch s) = 10^21*a.covered :=
    (e.other l.fit (Or.inr (Nat.le_of_eq l.endPos.symm))).trans m.eq
  have comparison := WideOperation.less z (scratch s) (scratch s+16)
  have pred : (!(decide (value z (scratch s) < value z (scratch s+16))) &&
      covered+duration ≤ period) = true ↔ Room c now a := by
    simp [Room,max,e.eq,UInt64.le_iff_toNat_le,sum,sec]
  have g := after.thenTail (stored e (by rw [l.endPos];omega))
  obtain ⟨t,last,res⟩ := FundWeight.run l a0 g covered duration d cast
  unfold weighted
  apply loadThen first
  apply FundSpec.skip scale
  apply FundSpec.skip mul
  apply FundSpec.skip mag
  apply loadThen comparison
  have post := build (F := fun y => Result s y out
    (a.integral + a.rate * dt c now a,a.covered+dt c now a)) last res
  exact (requireThen (err := fault) pred (fun _ => post)).map (by simp) (fun _ _ r => r)

end Program.FundCoverage
