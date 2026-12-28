import CollectOrder

namespace Program.CollectPrefix
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath
open CollectSequence
open CollectState
open CollectRiskFind CollectSerialized CollectPortfolio
open CollectSite Portfolio WideMemory
open WideDivide (pack)
open CollectProgress
open CollectSlot
open CollectGroup
open CollectRows

/-! Invariant at the boundary between two preparations. Row stride
is 80, of which only the first 64 bytes hold the settlement. -/
def cell (b : Book) (i : Nat) := b.ctx + UInt64.ofNat (160+80*i)
def visits (b : Book) : Nat → List Key
  | 0 => []
  | i+1 => (b.keys i).risk :: (b.keys i).state :: visits b i

def Outside (b : Book) (i : Nat) (j : Ptr) :=
  (j.toNat < b.ctx.toNat+32 ∨ b.ctx.toNat+40 ≤ j.toNat) ∧
  (j.toNat < b.ctx.toNat+80 ∨ b.ctx.toNat+128 ≤ j.toNat) ∧
  ∀ k < i, ¬ inSpanNat (cell b k) 64 j

structure Memory (b : Book) (base s : SvmState) (i : Nat) (rows : List Row) : Prop where
  site : Site s b.ctx b.p b.e b.c b.m b.xs (visits b i)
  sums : StoredSums s b.ctx (total rows)
  data : ∀ j x, rows[j]? = some x → SlotData s (cell b j) x
  depth : base.stackSp.toNat ≤ s.stackSp.toNat + 304*i
  below : s.stackSp.toNat ≤ base.stackSp.toNat
  keep : ∀ j : Ptr, base.stackSp.toNat ≤ j.toNat → Outside b i j → s.mem j = base.mem j
  trace : traceOf s = traceOf base

def Built (b : Book) (base : SvmState) (i : Nat) (s : SvmState) :=
  ∃ rows, Prefix b i rows ∧ Memory b base s i rows

structure Initial (b : Book) (base : SvmState) (n : Nat) : Prop where
  site : Site base b.ctx b.p b.e b.c b.m b.xs []
  sums : StoredSums base b.ctx zero
  cap : n ≤ 16
  space : 304*n ≤ base.stackSp.toNat
  limit : b.ctx.toNat+1440 ≤ 0x400000000
  maps : ∀ i < n, ∀ s, Built b base i s →
    Mapping s b.ctx b.p b.c b.m b.xs b.dir i (b.keys i)

variable {b : Book} {s t y : SvmState} {i j k n : Nat} {rows : List Row}
    {x : Row} {used : List Key}
variable {base : SvmState}

theorem initial (h : Initial b base n) : Built b base 0 base := by
  exact ⟨[],⟨by simp [Parsed],by simp,by simp⟩,h.site,h.sums,by simp,by simp,Nat.le_refl _,
    fun _ _ _ => rfl,rfl⟩

theorem position (h : Initial b base n) (cap : i < n) :
    (cell b i).toNat = b.ctx.toNat + (160+80*i) := by
  have limit := h.limit
  have max := h.cap
  exact u64_add_ofNat_toNat_noWrap (by omega)

theorem room (h : Initial b base n) (cap : i < n) (mem : Memory b base s i rows) :
    RowSpace s b.ctx (cell b i) (total rows) := by
  have pos := position h cap
  have depth := mem.depth
  have space := h.space
  have limit := h.limit
  have max := h.cap
  exact ⟨by omega,by omega,by omega,mem.sums⟩

theorem retained (h : Initial b base n) (cap : i < n) (prev : j < i)
    (step : Step s t b.ctx b.p (cell b i) b.e b.c b.m b.xs used (b.keys i) (total rows) x)
    (lo : s.stackSp.toNat ≤ b.ctx.toNat) {z : Row}
    (data : SlotData s (cell b j) z) : SlotData t (cell b j) z := by
  have first := position h (Nat.lt_trans prev cap)
  have last := position h cap
  have max := h.cap
  have limit := h.limit
  have keep (p : Ptr) (a : (cell b j).toNat ≤ p.toNat) (d : p.toNat ≤ (cell b j).toNat+48) :
      value t p = value s p :=
    WideMemory.unchanged (by unfold Fits;omega) (fun idx ge lt =>
      step.keep idx (by omega) (by unfold inSpanNat;omega) (.inr (by omega)) (.inr (by omega)))
  have word (off : Ptr) (small : off.toNat ≤ 48) :
      value t (cell b j+off) = value s (cell b j+off) := by
    have addr : (cell b j+off).toNat = (cell b j).toNat+off.toNat := u64_add_toNat_noWrap (by omega)
    exact keep _ (by omega) (by omega)
  exact ⟨(keep _ (by omega) (by omega)).trans data.checkpoint,
    (word 16 (by decide)).trans data.trade,(word 32 (by decide)).trans data.funding,
    (word 48 (by decide)).trans data.debt⟩

theorem append (h : Initial b base n) (cap : i < n) (parsed : Prefix b i rows)
    (mem : Memory b base s i rows)
    (step : Step s t b.ctx b.p (cell b i) b.e b.c b.m b.xs (visits b i) (b.keys i) (total rows) x) :
    Memory b base t (i+1) (rows ++ [x]) := by
  have len := parsed.parsed.size
  have level := step.level
  have depth := mem.depth
  have below := mem.below
  refine ⟨step.site,?_,?_,?_,by omega,?_,step.trace.trans mem.trace⟩
  · simpa only [total,List.foldl_append,List.foldl_cons,List.foldl_nil] using step.sums
  · intro j z item
    rw [List.getElem?_append,len] at item
    split at item
    · rename_i prev
      exact retained h cap prev step mem.site.view.lo (mem.data _ _ item)
    · rename_i gt
      have lt := (List.getElem?_eq_some_iff.mp item).choose
      rw [List.length_singleton] at lt
      have eq : j = i := by omega
      subst j
      simp at item
      subst z
      exact step.data
  · split at level <;> omega
  · intro j ge ex
    exact (step.keep j (by omega) (ex.2.2 i (by omega)) ex.1 ex.2.1).trans
      (mem.keep j ge ⟨ex.1,ex.2.1,fun k lt => ex.2.2 k (by omega)⟩)

end Program.CollectPrefix
