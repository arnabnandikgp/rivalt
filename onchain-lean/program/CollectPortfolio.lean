import CollectContribution

namespace Program.CollectPortfolio
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory GovernInput FundScratch
open WideDivide (pack)

/-! Compute the exact inputs to the final ceilings. No rounding
occurs during accumulation. Gains never reduce a different row's loss. -/
structure Sums where
  owed : Nat
  risk : Nat
  losses : Nat

def zero : Sums := ⟨0,0,0⟩

def add (a : Sums) (x : Row) : Sums :=
  ⟨a.owed + (due x).toNat, a.risk + CollectContribution.weight x,
    a.losses + CollectContribution.loss x⟩

def total (xs : List Row) : Sums := xs.foldl add zero

structure Bounded (a : Sums) (n : Nat) : Prop where
  due : a.owed ≤ n*(2*10^32)
  risk : a.risk ≤ n*10^27
  loss : a.losses ≤ n*(4*10^32)

theorem advance {a : Sums} {n : Nat} {x : Row} (b : Bounded a n)
    (validRow : Portfolio.valid x = true) : Bounded (add a x) (n+1) := by
  obtain ⟨_,d,_,l⟩ := CollectContribution.bounds validRow
  have w := (CollectContribution.products validRow).2
  obtain ⟨d0,w0,l0⟩ := b
  constructor <;> simp only [add,Nat.add_mul] <;> omega

theorem fits {a : Sums} {n : Nat} (h : Bounded a n) (cap : n ≤ 16) :
    a.owed < 2^128 ∧ a.risk < 2^128 ∧ a.losses < 2^128 := by
  obtain ⟨_,_,_⟩ := h
  omega

theorem bounded (xs : List Row) (h : ∀ x ∈ xs, Portfolio.valid x = true) :
    Bounded (total xs) xs.length := by
  suffices aux : ∀ a n, Bounded a n → Bounded (xs.foldl add a) (n+xs.length) by
    simpa [total] using aux zero 0 ⟨by decide,by decide,by decide⟩
  induction xs with
  | nil => exact fun _ _ b => b
  | cons x xs ih =>
    intro a n b
    rw [List.foldl_cons,List.length_cons,show n+(xs.length+1) = n+1+xs.length by omega]
    exact ih (fun y hy => h y (by simp [hy])) _ _ (advance b (h x (by simp)))

theorem exactSums (xs : List Row) (h : ∀ x ∈ xs, Portfolio.valid x = true) (a : Sums) :
    let t := xs.foldl add a
    (t.owed : Int) = a.owed + debt xs ∧
    (t.risk : Int)*quantum = (a.risk : Int)*quantum + (xs.map requirement).sum ∧
    (t.losses : Int) = a.losses - Risk.losses (claims xs) := by
  induction xs generalizing a with
  | nil => simp [debt,claims,Risk.losses]
  | cons x xs ih =>
    have hx := h x (by simp)
    have tail := ih (fun y hy => h y (by simp [hy])) (add a x)
    have d := (CollectContribution.bounds hx).1
    have scaled := CollectContribution.scaled hx
    have neg := CollectContribution.sign x
    simp only [List.foldl_cons,add,Int.natCast_add,Int.add_mul,claims,List.map_cons,Risk.losses,
      debt,List.sum_cons,scaled] at tail ⊢
    unfold CollectContribution.claim at neg
    omega

structure StoredSums (s : SvmState) (ctx : Ptr) (a : Sums) : Prop where
  owed : value s (ctx+80) = a.owed
  risk : value s (ctx+96) = a.risk
  losses : value s (ctx+112) = a.losses

theorem admission {s : SvmState} {ctx : Ptr} {xs : List Row}
    (cap : xs.length ≤ 16) (order : xs.Pairwise (fun x y => x.market < y.market))
    (h : ∀ x ∈ xs, Portfolio.valid x = true) (cells : StoredSums s ctx (total xs)) :
    CollectAdmission.Totals s ctx xs := by
  obtain ⟨d,w,l⟩ := exactSums xs h zero
  refine ⟨cap,order,h,?_,?_,?_⟩
  · rw [cells.owed];simpa [zero,total] using d
  · rw [cells.risk];simpa [zero,total] using w
  · rw [cells.losses];simpa [zero,total] using l

end Program.CollectPortfolio
