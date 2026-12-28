import CollectDust

namespace Program.CollectCost
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Portfolio WideMemory OwnerEvents CollectCeiling CollectCharge CollectDebit

def cost (ctx r : Ptr) : SolanaM Ptr := do
  let z ← advance ctx r
  CollectDust.write ctx r z.1
  return z.2

structure Priced (s t : SvmState) (ctx r : Ptr) (total paid d : Nat) : Prop where
  next : Paid t ctx (paid + d)
  debt : value t (r+48) = d
  dust : value t (r+64) = surplus total paid d
  keep : ∀ j : Ptr, (j.toNat < ctx.toNat+128 ∨ ctx.toNat+152 ≤ j.toNat) →
    (j.toNat < r.toNat+64 ∨ r.toNat+80 ≤ j.toNat) → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

variable {total paid d : Nat} {s t : SvmState} {ctx r : Ptr}

theorem step (gap : ctx.toNat+160 ≤ r.toNat) (room : r.toNat+80 ≤ 2^64)
    (h : Budget total paid d) (pos : 0 < d) (sum : value s (ctx+80) = total)
    (before : Paid s ctx paid) (dueAt : value s (r+48) = d) :
    ∃ t, cost ctx r s = .ok (UInt64.ofNat (delta paid d)) t ∧ Priced s t ctx r total paid d := by
  obtain ⟨u,advanceOk,moved⟩ := CollectDebit.step (by omega) h before dueAt
  have x : (ctx+80).toNat = ctx.toNat+80 := u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  have p : (ctx+128).toNat = ctx.toNat+128 := u64_add_ofNat_toNat_noWrap (k := 128) (by omega)
  have w : (ctx+144).toNat = ctx.toNat+144 := u64_add_ofNat_toNat_noWrap (k := 144) (by omega)
  have y : (r+48).toNat = r.toNat+48 := u64_add_ofNat_toNat_noWrap (k := 48) (by omega)
  have z : (r+64).toNat = r.toNat+64 := u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  have unchanged (a : Ptr) (f : Fits a)
      (g : a.toNat+16 ≤ ctx.toNat+128 ∨ ctx.toNat+152 ≤ a.toNat) :
      value u a = value s a :=
    WideMemory.unchanged f (fun j ge lt => moved.keep j (by omega))
  have a : value u (ctx+80) = total :=
    (unchanged _ (by unfold Fits;omega) (by omega)).trans sum
  have charge : (UInt64.ofNat (billed (paid+d))).toNat = billed (paid+d) :=
    Nat.mod_eq_of_lt h.limits.2.2.1
  obtain ⟨t,stored,dust⟩ := CollectDust.step (r := r) h pos a moved.paid.ticks charge
    (by unfold Fits;omega) (by unfold Fits;omega) (by unfold Apart;omega)
  have old : t.readU64 (ctx+144) = u.readU64 (ctx+144) :=
    MemBytes.readU64_of_mem_eq (by omega)
      (fun j ge lt => dust.keep j (by unfold WideMemory.Outside inSpanNat;omega))
  refine ⟨t,?_,⟨?_,?_⟩,?_,dust.eq,?_,dust.level.trans moved.level,dust.quiet.trans moved.quiet⟩
  · simp only [cost,Bind.bind,SolanaM.bind,advanceOk,stored];rfl
  · rw [dust.other (by unfold Fits;omega) (by unfold Apart;omega),moved.paid.ticks]
  · rw [old,moved.paid.charged]
  · rw [dust.other (by unfold Fits;omega) (by unfold Apart;omega),
      unchanged _ (by unfold Fits;omega) (by omega),dueAt]
  · intro j out ex
    exact (dust.keep j (by unfold WideMemory.Outside inSpanNat;omega)).trans (moved.keep j out)

end Program.CollectCost
