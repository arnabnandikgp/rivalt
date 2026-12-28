import CollectRegister

namespace Program.CollectFirstSet
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView CollectBits CollectWitness
open CollectPrefix CollectRows CollectBudgetPass CollectBefore

/-! The scan records market keys in reverse order. Identify the same
set in the forward payment schedule using only reachable mappings. -/
theorem append (dir : RiskWire.Directory) (c : Context) (xs ys : List Row) :
    future dir c (xs ++ ys) = future dir c xs ++ future dir c ys := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    rw [List.cons_append,future,future,ih]
    split <;> rfl

variable {b : Book} {base s : SvmState} {n i : Nat} {rows : List Row}

theorem prefixes (init : Initial b base n) (cap : i ≤ n) (prefixOk : Prefix b i rows) :
    (∃ t, Built b base i t) ∧
      ∀ k, k ∈ visits b i ↔ k ∈ future b.dir b.c rows := by
  induction i generalizing rows with
  | zero =>
    have empty := List.eq_nil_of_length_eq_zero prefixOk.parsed.size
    exact ⟨⟨_,CollectPrefix.initial init⟩,fun k => by rw [empty];rfl⟩
  | succ i ih =>
    obtain ⟨earlier,x,prev,_,hit,eq⟩ := CollectOrder.back prefixOk
    obtain ⟨⟨u,mem⟩,same⟩ := ih (by omega) prev
    have map := (init.maps i (by omega) u mem).directory
    have market : x.market = RiskWire.marketAt b.m i := CollectRows.market hit.1
    have step := CollectBlock.step init (i := i) (by omega) mem
    obtain ⟨v,run⟩ := step.complete ⟨_,prefixOk⟩
    refine ⟨⟨v,(step.committed run).2⟩,?_⟩
    intro k
    rw [eq,append,future,market,map,visits]
    simp only [List.mem_cons,List.mem_append,same,future,List.not_mem_nil]
    grind

theorem register (init : Initial b base n) (prefixOk : Prefix b n rows) (mem : Memory b base s n rows) :
    Register s b.ctx b.xs (CollectSeries.initial b.m b.xs) b.dir b.c rows := by
  have same := (prefixes init (Nat.le_refl _) prefixOk).2
  exact ⟨rfl,sameList (seen mem.site.view) same⟩

theorem size {ctx a r l : Ptr} {e : Env} {dir : RiskWire.Directory} {c : Context}
    {f : Custody.State} {total prior : Nat} {st out : Cross.Stage} {t : SvmState}
    (h : CollectSweep.Ready ctx a l e dir c f total s st r i prior rows)
    (op : CollectSweep.applyAll s ctx a r l i rows.length = .ok () t)
    (ok : CollectSeries.run e dir c st i total prior rows = some out) :
    out.margin.data.length = st.margin.data.length := by
  induction rows generalizing s st r i prior with
  | nil => rw [CollectSeries.empty] at ok;cases ok;rfl
  | cons x xs ih =>
    obtain ⟨keys,lookup,input,more⟩ := h
    rw [List.length_cons,CollectSweep.next] at op
    rw [CollectSeries.next lookup,Option.bind_eq_some_iff] at ok
    obtain ⟨u,first,last⟩ := op
    obtain ⟨mid,credit,rest⟩ := ok
    have room : 154+96*i+76 ≤ st.margin.data.length := by
      rcases input with flat | ⟨_,row⟩
      · exact flat.room
      · exact row.before.bound
    have unchanged := CollectSweep.unchanged (e := e) (c := c) (st := st) (keys := keys)
      (x := x) (total := total) (prior := prior) credit
    rw [ih (more _ _ first credit) last rest]
    simp only [CollectSeries.project,unchanged,Cross.updateSlot,Wire.put,Cross.enc,List.length_append,
      List.length_take,List.length_drop,width]
    omega

end Program.CollectFirstSet
