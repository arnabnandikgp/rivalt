import FundSpec

namespace Program.FundDeviation
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage WideMemory Epoch OwnerEvents FundDepth FundSpec

theorem absolute (a m : Nat) (ha : a ≤ 10^23) (hm : m ≤ 10^23) :
    let d := (2^128+a-m) % 2^128
    (if 2^127 ≤ d then 2^128-d else d) = gap a m := by
  unfold gap
  dsimp only
  split <;> omega

theorem deviation (s : SvmState) {tmp c : Ptr} (m a : Ptr)
    (fit : Fits tmp) (fc : Fits c) (apart : Apart tmp c)
    (ha : value s a ≤ 10^23) (hm : value s m ≤ 10^23) :
    Spec s (Fund.deviation tmp m a c) (gap (value s a) (value s m)*10000 ≤ value s c)
      (fun t => Stored s t tmp (gap (value s a) (value s m)*10000)) := by
  obtain ⟨u,sub,d⟩ := WideOperation.sub s fit a m
  obtain ⟨v,mag,e⟩ := WideOperation.abs u fit tmp
  rw [d.eq,absolute _ _ ha hm] at e
  obtain ⟨w,mul,f⟩ := WideOperation.times v fit tmp 10000
  have lim : gap (value s a) (value s m)*10000 < 2^128 := by unfold gap;omega
  rw [e.eq,show (10000:Ptr).toNat = 10000 by rfl,Nat.mod_eq_of_lt lim] at f
  have mem := (d.append e).append f
  unfold Fund.deviation
  apply FundSpec.skip sub
  apply FundSpec.skip mag
  apply FundSpec.skip mul
  have cond : (!(decide (value w c < value w tmp))) = true ↔
      gap (value s a) (value s m)*10000 ≤ value s c := by
    simp [mem.eq,mem.other fc apart]
  have done := (check w _ 6029 cond).map (G := fun t => Stored s t tmp
    (gap (value s a) (value s m)*10000)) Iff.rfl (by rintro _ _ rfl;exact mem)
  constructor
  · intro p
    obtain ⟨t,h⟩ := done.complete p
    exact ⟨t,(bind_ok_iff ..).mpr ⟨_,_,WideOperation.less ..,h⟩⟩
  · intro t ok
    simp only [Bind.bind,SolanaM.bind,WideOperation.less] at ok
    exact done.committed ok

def choose (delta m b a : Ptr) (neg : Bool) : SolanaM Unit := do
  if neg then Wide.sub delta m a
  else if ← Wide.less m b then Wide.sub delta b m else Wide.set delta 0 0

theorem chosen (s : SvmState) {delta m b a : Ptr} {x : Depth}
    (fit : Fits delta) (hm : value s m = mid x)
    (hb : value s b = bid x) (ha : value s a = ask x) :
    WideOperation.Writes s (choose delta m b a (negative x)) delta (distance x) := by
  have pm := size s m
  have pb := size s b
  rw [hm] at pm
  rw [hb] at pb
  simp only [choose,distance,negative,decide_eq_true_eq]
  split
  · have h := WideOperation.sub s fit m a
    rw [hm,ha,show (2^128+mid x-ask x)%2^128 = mid x-ask x by omega] at h
    exact h
  · simp only [WideOperation.Writes,Bind.bind,SolanaM.bind,WideOperation.less,hm,hb,decide_eq_true_eq]
    split
    · have h := WideOperation.sub s fit b m
      rw [hb,hm,show (2^128+bid x-mid x)%2^128 = bid x-mid x by omega] at h
      exact h
    · rw [show bid x-mid x = 0 by omega]
      exact WideOperation.set s fit 0 0

end Program.FundDeviation
