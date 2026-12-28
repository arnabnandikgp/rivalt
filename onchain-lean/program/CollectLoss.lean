import CollectMark

namespace Program.CollectLoss
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory GovernInput FundScratch
open WideDivide (pack)
open CollectContribution CollectPortfolio

def take (dst p : Ptr) : SolanaM Unit := do
  if ← Wide.sign p then Wide.sub dst dst p

variable {s : SvmState} {dst p : Ptr} {x : Row} {a : Sums} {i : Nat}

theorem carry (old : Nat) (z : Int) (neg : z < 0)
    (bound : old + (-z).toNat < 2^128) :
    (2^128 + old - pack z) % 2^128 = old + (-z).toNat := by
  unfold pack
  omega

theorem run (fit : Fits dst) (hx : Portfolio.valid x = true)
    (sum : Bounded a i) (room : i < 16)
    (old : value s dst = a.losses) (paid : value s p = pack (claim x)) :
    WideOperation.Writes s (take dst p) dst (add a x).losses := by
  have lim : (claim x).natAbs < 2^127 := by have := (bounds hx).2.2.1;omega
  have h := FundSigned.representable _ lim
  rw [← paid] at h
  have test := CollectCredits.neg s p _ h
  have bound := (fits (advance sum hx) (by omega)).2.2
  simp only [WideOperation.Writes,take,Bind.bind,SolanaM.bind,test,decide_eq_true_eq]
  split
  · rename_i neg
    obtain ⟨t,ok,out⟩ := WideOperation.sub s fit dst p
    rw [old,paid,carry _ _ neg bound] at out
    exact ⟨t,ok,out⟩
  · rename_i pos
    have eq : loss x = 0 := by unfold loss;omega
    rw [add,eq,Nat.add_zero]
    exact ⟨s,rfl,old,fun _ _ => rfl,rfl,rfl⟩

end Program.CollectLoss
