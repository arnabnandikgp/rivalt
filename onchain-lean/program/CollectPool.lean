import CollectFunding
import OwnerProof

namespace Program.CollectPool
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Portfolio WideMemory OwnerEvents CollectCeiling CollectCharge

/-! The program checks both additions after writing the wrapped
words. Detecting a carry is equivalent to rejecting that unbounded sum. -/
def add (pool row : Ptr) : SolanaM Unit := do
  Wide.add (pool+48) (pool+48) (row+48)
  Wide.add (pool+64) (pool+64) (row+64)

def check (pool row : Ptr) : SolanaM Unit := do
  SolanaM.require (!(← Wide.less (pool+48) (row+48)) && !(← Wide.less (pool+64) (row+64))) 6010

structure Room (pool row : Ptr) : Prop where
  endRow : row.toNat+80 ≤ pool.toNat
  endPool : pool.toNat+88 ≤ 2^64

structure Written (s t : SvmState) (p : Ptr) (a b : Nat) : Prop where
  principal : value t (p+48) = a
  dust : value t (p+64) = b
  keep : ∀ j : Ptr, j.toNat < p.toNat+48 ∨ p.toNat+80 ≤ j.toNat → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

variable {p r : Ptr} {s t : SvmState} {a b : Nat}

theorem write (s : SvmState) (h : Room p r) :
    ∃ t, add p r s = .ok () t ∧ Written s t p
      ((value s (p+48) + value s (r+48)) % 2^128)
      ((value s (p+64) + value s (r+64)) % 2^128) := by
  obtain ⟨before,after⟩ := h
  have x : (p+48).toNat = p.toNat+48 := u64_add_ofNat_toNat_noWrap (k := 48) (by omega)
  have y : (p+64).toNat = p.toNat+64 := u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  have z : (r+64).toNat = r.toNat+64 := u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  have fx : Fits (p+48) := by unfold Fits;omega
  have fy : Fits (p+64) := by unfold Fits;omega
  have fz : Fits (r+64) := by unfold Fits;omega
  obtain ⟨u,first,pr⟩ := WideOperation.add s fx (p+48) (r+48)
  obtain ⟨t,second,ds⟩ := WideOperation.add u fy (p+64) (r+64)
  rw [pr.other fy (by unfold Apart;omega),pr.other fz (by unfold Apart;omega)] at ds
  refine ⟨t,?_,(ds.other fx (by unfold Apart;omega)).trans pr.eq,ds.eq,?_,
    ds.level.trans pr.level,ds.quiet.trans pr.quiet⟩
  · simp only [add,Bind.bind,SolanaM.bind,first,second]
  · intro j ex
    exact (ds.keep _ (by unfold WideMemory.Outside inSpanNat;omega)).trans
      (pr.keep _ (by unfold WideMemory.Outside inSpanNat;omega))

theorem carry {x y : Nat} (lo : x < 2^128) (hi : y < 2^128) :
    ¬ (x+y) % 2^128 < y ↔ x+y < 2^128 := by omega

theorem readRow (h : Room p r) (out : Written s t p a b) :
    value t (r+48) = value s (r+48) ∧ value t (r+64) = value s (r+64) := by
  obtain ⟨before,after⟩ := h
  have x : (r+48).toNat = r.toNat+48 := u64_add_ofNat_toNat_noWrap (k := 48) (by omega)
  have y : (r+64).toNat = r.toNat+64 := u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  constructor <;> exact WideMemory.unchanged (by unfold Fits;omega)
    (fun j _ lt => out.keep j (by omega))

theorem checked (h : Room p r) (out : Written s t p
    ((value s (p+48) + value s (r+48)) % 2^128)
    ((value s (p+64) + value s (r+64)) % 2^128)) :
    check p r t = if value s (p+48) + value s (r+48) < 2^128 ∧
        value s (p+64) + value s (r+64) < 2^128 then .ok () t else .err 6010 t := by
  obtain ⟨x,y⟩ := readRow h out
  simp only [check,Bind.bind,SolanaM.bind,WideOperation.less,SolanaM.require,
    Bool.and_eq_true,Bool.not_eq_true',decide_eq_false_iff_not,x,y,out.principal,out.dust,
    carry (size _ _) (size _ _)]
  split <;> rfl

end Program.CollectPool
