import FundSettlement
import FundIncrement

namespace Program.FundGrace
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement

structure Output (s t : SvmState) (q : Ptr) (r : Quotient) : Prop where
  quo : value t q = WideDivide.pack r.ticks
  rem : value t (q+16) = WideDivide.pack r.remainder
  den : value t (q+32) = r.denominator
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → ¬ inSpanNat q 48 j → t.mem j = s.mem j
  level : t.stackSp.toNat ≤ s.stackSp.toNat
  quiet : traceOf t = traceOf s

def empty (q : Ptr) : SolanaM Unit := do
  Wide.set q 0 0
  Wide.set (q+16) 0 0
  Wide.set (q+32) 1 0

def delay (period : Ptr) : Ptr := if period == 60 then 10 else 120

def wait (q stop now period : Ptr) : SolanaM Unit := do
  SolanaM.require (stop+delay period < 0x8000000000000000) 6010
  SolanaM.require (now >= stop+delay period) 6032
  empty q

theorem grace (f : Raw) :
    (delay (FundContext.period f)).toNat = (config f).grace ∧ (config f).grace ≤ 120 := by
  unfold delay FundContext.period config schedule
  split <;> simp

theorem zero (s : SvmState) (q : Ptr) (room : q.toNat+48 ≤ 2^64) :
    Spec s (empty q) True (fun t => Output s t q ⟨0,0,1⟩) := by
  have p16 : (q+16).toNat = q.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have p32 : (q+32).toNat = q.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  have a : Fits q := by unfold Fits;omega
  have b : Fits (q+16) := by unfold Fits;omega
  have c : Fits (q+32) := by unfold Fits;omega
  obtain ⟨u,op,first⟩ := WideOperation.set s a 0 0
  obtain ⟨v,put,second⟩ := WideOperation.set u b 0 0
  obtain ⟨t,last,third⟩ := WideOperation.set v c 1 0
  have ok : empty q s = .ok () t :=
    (bind_ok_iff ..).mpr ⟨(),_,op,(bind_ok_iff ..).mpr ⟨(),_,put,last⟩⟩
  apply build ok
  refine ⟨(third.other a (by unfold Apart;omega)).trans
    ((second.other a (by unfold Apart;omega)).trans first.eq),
    (third.other b (by unfold Apart;omega)).trans second.eq,third.eq,?_,?_,
    third.quiet.trans (second.quiet.trans first.quiet)⟩
  · intro j _ miss
    unfold inSpanNat at miss
    exact (third.keep j (by unfold Outside inSpanNat;omega)).trans
      ((second.keep j (by unfold Outside inSpanNat;omega)).trans
        (first.keep j (by unfold Outside inSpanNat;omega)))
  · rw [third.level,second.level,first.level];exact Nat.le_refl _

theorem run (s : SvmState) (f : Raw) (q stop now : Ptr) (room : q.toNat+48 ≤ 2^64)
    (bound : stop.toNat < 2^63) (time : now.toNat < 2^63) :
    Spec s (wait q stop now (FundContext.period f))
      (stop.toNat+(config f).grace ≤ now.toNat) (fun t => Output s t q ⟨0,0,1⟩) := by
  have size := (grace f).2
  have sum : (stop+delay (FundContext.period f)).toNat = stop.toNat+(config f).grace := by
    rw [UInt64.toNat_add,(grace f).1,Nat.mod_eq_of_lt (by omega)]
  have checks : stop.toNat+(config f).grace ≤ now.toNat ↔
      (stop+delay (FundContext.period f) < 0x8000000000000000 ∧
        stop+delay (FundContext.period f) ≤ now ∧ True) := by
    simp only [and_true,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,sum,
      show (0x8000000000000000:Ptr).toNat = 2^63 by rfl]
    omega
  unfold wait
  refine Spec.map ?_ checks (fun _ _ h => h)
  apply requireThen (iff_of_eq decide_eq_true_eq)
  intro _
  apply requireThen (iff_of_eq decide_eq_true_eq)
  intro _
  exact zero s q room

end Program.FundGrace
