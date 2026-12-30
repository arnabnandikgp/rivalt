import CollectRowTotals

namespace Program.CollectFold
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory GovernInput FundScratch
open WideDivide (pack)
open CollectContribution CollectPortfolio CollectScratch
open CashWire OwnerImage CollectSerialized
open CollectRowTotals

/-! A real preparation after directory resolution. The row and all
three totals survive in the caller's memory. There is no assumption
about the validity of the new position or the result of admission. -/
variable {s t u y : SvmState} {p a ctx r : Ptr} {i k : Nat} {m risk : Raw} {z : Sums}
    {x : Row} {xs : List Row}

theorem accumulate (h : Start t p a ctx r m risk z) (cap : i < 16)
    (b : Bounded z k) (small : k < 16)
    (v : Portfolio.valid (CollectRates.row m risk i) = true)
    (row : CollectRow.Result t u r (CollectRates.row m risk i)) :
    ∃ y, CollectConnect.scaled ctx (slot p i) r a t u = .ok () y ∧
        CollectAdvance.Effect u y ctx (add z (CollectRates.row m risk i)) := by
  let q := t.readU64 (slot p i+4)
  have L : q.toBitVec.toInt = (CollectRates.row m risk i).leg.q :=
    congrArg Risk.Leg.q (CollectLeg.decoded h.im.margin h.im.ml i cap)
  have qty : (CollectLeg.size q).toNat = (CollectRates.row m risk i).leg.q.natAbs := by
    rw [← L]; exact (CollectLeg.quantity q).1
  have sign : q ≥ 0x8000000000000000 ↔ (CollectRates.row m risk i).leg.q < 0 := by
    rw [← L]; simpa only [CollectLeg.short,decide_eq_true_eq] using (CollectLeg.quantity q).2
  have level := row.level
  have room := h.room
  have sep := h.sep
  exact CollectUpdate.run (area h cap) (fields h cap v row) v qty sign
      (by split at level <;> omega) (by omega) small b (prior h row)

structure Output (t y : SvmState) (ctx r : Ptr) (x : Row) (z : Sums) : Prop where
  sums : StoredSums y ctx z
  checkpoint : value y r = pack (settled x).checkpoint
  trade : value y (r+16) = pack (settled x).trading
  funding : value y (r+32) = pack (settled x).funding
  debt : value y (r+48) = pack (due x)
  keep : ∀ j : Ptr, t.stackSp.toNat ≤ j.toNat → ¬inSpanNat r 64 j →
    (j.toNat < ctx.toNat+80 ∨ ctx.toNat+128 ≤ j.toNat) → y.mem j = t.mem j
  level : y.stackSp.toNat+64+(if x.leg.q = 0 then 0 else 48) = t.stackSp.toNat
  trace : OwnerEvents.traceOf y = OwnerEvents.traceOf t

theorem joined (h : Start t p a ctx r m risk z) (row : CollectRow.Result t u r x)
    (endState : CollectAdvance.Effect u y ctx (add z x)) : Output t y ctx r x (add z x) := by
  have lo := row.level
  have top := h.im.above
  have hi := h.high
  have bound := h.im.marginAbove
  have limit := p.toNat_lt
  have same (j : Ptr) (start : r.toNat ≤ j.toNat) (stop : j.toNat ≤ r.toNat+48) :
      value y j = value u j :=
    unchanged (by unfold Fits;omega) (fun l l1 _ => endState.keep l (by omega) (.inr (by omega)))
  have tail (j : Ptr) (le : j.toNat ≤ 48) : value y (r+j) = value u (r+j) := by
    have pos : (r+j).toNat = r.toNat+j.toNat := u64_add_toNat_noWrap (by omega)
    exact same _ (by omega) (by omega)
  have depth := endState.level
  exact ⟨endState.stored,(same r (by omega) (by omega)).trans row.checkpoint,
    (tail 16 (by decide)).trans row.trade,(tail 32 (by decide)).trans row.funding,
    (tail 48 (by decide)).trans row.debt,fun j ge ex span =>
      (endState.keep _ (by omega) span).trans (row.keep _ ge ex),by omega,
    endState.trace.trans row.trace⟩

theorem checked (h : Start t p a ctx r m risk z) (cap : i < 16)
    (b : Bounded z k) (small : k < 16)
    (resolved : CollectWalk.resolve ctx (slot p i) s = .ok a t) :
    let x := CollectRates.row m risk i
    FundSpec.Spec s (Collect.prepare ctx (slot p i) r) (Portfolio.valid x = true)
      (fun y => Output t y ctx r x (add z x)) := by
  intro x
  have spec := CollectSerialized.checked h.im cap
  constructor
  · intro valid
    obtain ⟨u,op⟩ := spec.complete valid
    have post := (spec.committed op).2
    obtain ⟨y,rest,_⟩ := accumulate h cap b small valid post
    exact ⟨y,(CollectConnect.prepared cap h.im resolved y).mpr ⟨valid,u,op,post,rest⟩⟩
  · intro y ok
    obtain ⟨valid,u,_,post,rest⟩ := (CollectConnect.prepared cap h.im resolved y).mp ok
    obtain ⟨w,op,last⟩ := accumulate h cap b small valid post
    rw [rest] at op
    cases op
    exact ⟨valid,joined h post last⟩

theorem decision (h : Start t p a ctx r m risk (total xs)) (cap : i < 16)
    (priorValid : ∀ x ∈ xs, Portfolio.valid x = true) (small : xs.length < 16)
    (resolved : CollectWalk.resolve ctx (slot p i) s = .ok a t)
    (ok : Collect.prepare ctx (slot p i) r s = .ok () y)
    (order : (xs ++ [CollectRates.row m risk i]).Pairwise (fun x y => x.market < y.market))
    (cash held amount : Ptr) :
    let rows := xs ++ [CollectRates.row m risk i]
    Collect.admit ctx cash held amount y =
      match plan cash.toNat held.toNat amount.toNat rows with
      | none => .err 6012 y
      | some (available,_) => .ok (UInt64.ofNat available.toNat) y := by
  intro rows
  obtain ⟨v,out⟩ := (checked h cap (bounded xs priorValid) small resolved).committed ok
  have validRows : ∀ x ∈ rows, Portfolio.valid x = true := by
    intro x hx
    rcases List.mem_append.mp hx with before | last
    · exact priorValid x before
    · rw [List.mem_singleton.mp last];exact v
  have allRows : StoredSums y ctx (total rows) := by
    simpa only [rows,total,List.foldl_append,List.foldl_cons,List.foldl_nil] using out.sums
  have len : rows.length ≤ 16 := by simp only [rows,List.length_append,List.length_singleton];omega
  exact CollectAdmission.decision (admission len order validRows allRows) cash held amount

end Program.CollectFold
