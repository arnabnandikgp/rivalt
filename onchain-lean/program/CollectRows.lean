import CollectGroup

namespace Program.CollectRows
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

/-! The reference reads each margin slot once in index order.
No assumption that the markets are already sorted is needed. -/
structure Book where
  ctx : Ptr
  p : Ptr
  e : Env
  c : Context
  m : Raw
  xs : List Raw
  dir : RiskWire.Directory
  keys : Nat → RiskWire.Keys

def load (b : Book) := Cross.inputs b.e.runtime b.dir b.e.clock b.c b.m b.xs

def Next (b : Book) (i : Nat) (x : Row) :=
  Good b.e b.dir b.c b.m b.xs i x

def Ordered (b : Book) (i : Nat) :=
  i = 0 ∨ RiskWire.marketAt b.m (i-1) < RiskWire.marketAt b.m i

def Parsed (b : Book) (i : Nat) (rows : List Row) :=
  (List.range i).mapM (load b) = some rows

structure Prefix (b : Book) (i : Nat) (rows : List Row) : Prop where
  parsed : Parsed b i rows
  sorted : rows.Pairwise (fun x y => x.market < y.market)
  valid : ∀ x ∈ rows, Portfolio.valid x = true

def Ready (b : Book) (i : Nat) := ∃ rows, Prefix b i rows

variable {b : Book} {s t y : SvmState} {i j k n : Nat} {rows : List Row}
    {x : Row} {used : List Key}

theorem parsed (b : Book) (i : Nat) (rows : List Row) :
    Parsed b (i+1) rows ↔ ∃ earlier x, Parsed b i earlier ∧ load b i = some x ∧
      rows = earlier ++ [x] := by
  simp [Parsed,List.range_succ,List.mapM_append,List.mapM_cons,Option.bind_eq_some_iff]
  grind

theorem market (h : load b i = some x) : x.market = RiskWire.marketAt b.m i := by
  simp [load,Cross.inputs,Option.bind_eq_some_iff] at h
  obtain ⟨_,_,hit⟩ := h
  exact (RiskWire.loaded hit).1

theorem Parsed.size (h : Parsed b i rows) : rows.length = i := by
  induction i generalizing rows with
  | zero =>
    simp [Parsed] at h
    simp [← h]
  | succ i ih =>
    obtain ⟨earlier,x,prev,_,rfl⟩ := (parsed ..).mp h
    simp [ih prev]

theorem Parsed.member (h : Parsed b i rows) (atIndex : rows[j]? = some x) :
    load b j = some x := by
  induction i generalizing rows with
  | zero =>
    have empty := List.eq_nil_of_length_eq_zero h.size
    simp [empty] at atIndex
  | succ i ih =>
    obtain ⟨earlier,a,prev,last,rfl⟩ := (parsed ..).mp h
    rw [List.getElem?_append,prev.size] at atIndex
    split at atIndex
    · exact ih prev atIndex
    · rename_i stop
      obtain ⟨lt,eq⟩ := List.getElem?_eq_some_iff.mp atIndex
      rw [List.length_singleton] at lt
      have idx : j = i := by omega
      subst j
      simp at atIndex
      rw [last,atIndex]

theorem Prefix.unique (h : Prefix b i rows) {ys : List Row} (p : Parsed b i ys) : ys = rows :=
  Option.some.inj (Eq.trans (Eq.symm p) h.parsed)

end Program.CollectRows
