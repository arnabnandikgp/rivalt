import CollectCharge
import WideOperation

namespace Program.CollectDebit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Portfolio WideMemory OwnerEvents CollectCeiling CollectCharge

/-! The paid accumulator occupies exactly 24 bytes. Both result
words are computed from the in-place wide sum. -/
def advance (ctx r : Ptr) : SolanaM (Ptr × Ptr) := do
  Wide.add (ctx+128) (ctx+128) (r+48)
  let charged ← Collect.ceiling (ctx+128) 1000000000000
  let atoms := charged - (← loadU64 ctx 144)
  storeU64 ctx 144 charged
  return (charged,atoms)

structure Paid (s : SvmState) (ctx : Ptr) (paid : Nat) : Prop where
  ticks : value s (ctx+128) = paid
  charged : (s.readU64 (ctx+144)).toNat = billed paid

structure Moved (s t : SvmState) (ctx : Ptr) (n : Nat) : Prop where
  paid : Paid t ctx n
  keep : ∀ j : Ptr, j.toNat < ctx.toNat+128 ∨ ctx.toNat+152 ≤ j.toNat → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

variable {total paid d : Nat} {s t : SvmState} {ctx r : Ptr}

theorem step (room : ctx.toNat+152 ≤ 2^64) (h : Budget total paid d)
    (before : Paid s ctx paid) (dueAt : value s (r+48) = d) :
    ∃ t, advance ctx r s = .ok (UInt64.ofNat (billed (paid+d)),UInt64.ofNat (delta paid d)) t ∧
      Moved s t ctx (paid+d) := by
  have p : (ctx+128).toNat = ctx.toNat+128 := u64_add_ofNat_toNat_noWrap (k := 128) (by omega)
  have a : (ctx+144).toNat = ctx.toNat+144 := u64_add_ofNat_toNat_noWrap (k := 144) (by omega)
  have fit : Fits (ctx+128) := by unfold Fits;omega
  obtain ⟨limit,order,small,_⟩ := h.limits
  obtain ⟨u,add,out⟩ := WideOperation.add s fit (ctx+128) (r+48)
  rw [before.ticks,dueAt,Nat.mod_eq_of_lt limit] at out
  let w := UInt64.ofNat (billed (paid+d))
  have bill : w.toNat = billed (paid+d) := Nat.mod_eq_of_lt small
  have ceil : Collect.ceiling (ctx+128) 1000000000000 u = .ok w u := by
    rw [CollectCeiling.read _ _ _ (by decide) (by decide),out.eq,answer]
    exact ite_eq_left small
  have old : (u.readU64 (ctx+144)).toNat = billed paid := by
    have same : u.readU64 (ctx+144) = s.readU64 (ctx+144) :=
      MemBytes.readU64_of_mem_eq (by omega)
        (fun j ge lt => out.keep j (by unfold WideMemory.Outside inSpanNat;omega))
    rw [same,before.charged]
  have diff : w - u.readU64 (ctx+144) = UInt64.ofNat (delta paid d) := by
    apply UInt64.toNat_inj.mp
    rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by omega)),bill,old]
    exact (Nat.mod_eq_of_lt (by omega : billed (paid+d) - billed paid < 2^64)).symm
  let y := u.writeU64 (ctx+144) w
  have keep (j : Ptr) (ex : j.toNat < ctx.toNat+144 ∨ ctx.toNat+152 ≤ j.toNat) :
      y.mem j = u.mem j := MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  refine ⟨y,?_,⟨?_,?_⟩,?_,out.level,out.quiet⟩
  · simp only [advance,Bind.bind,SolanaM.bind,add,ceil,loadU64,rawLoadU64,diff,
      storeU64,rawStoreU64,Pure.pure,SolanaM.pure]
    rfl
  · exact (WideMemory.unchanged fit (fun j ge lt => keep j (by omega))).trans out.eq
  · simp only [y,SvmState.readU64_writeU64_same,bill]
  · intro j ex
    exact (keep j (by omega)).trans (out.keep _ (by unfold WideMemory.Outside inSpanNat;omega))

end Program.CollectDebit
