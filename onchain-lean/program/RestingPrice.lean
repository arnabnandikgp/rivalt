import RestingPaths

namespace Program.RestingPrice
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Portfolio (unit Row requirement initial)
open Rivalt.Risk (claim trade)
open Rivalt.Cash (atoms)
variable {pre post : List Row} {x : Row} {qty limit realized funded reserved : Int}

/-- Placement marks the existing legs without withdrawing or collecting
their claims. Only nonpositive contributions enter eligible collateral. -/
def negative (x : Row) := min (claim x.leg x.price x.index) 0

def eligible (funded reserved : Int) (xs : List Row) :=
  funded - reserved * unit + (xs.map negative).sum

def preview (x : Row) (qty limit realized : Int) :=
  {x with leg := trade x.leg qty (qty*limit) realized x.index}

def rounded (weighted : Int) := (weighted + 10000*unit-1) / (10000*unit)

/-- The affected market supplies the change in loss. The rest of
the portfolio still affects the aggregate initial margin ceiling. -/
def delta (x : Row) (qty limit : Int) :=
  let prior := claim x.leg x.price x.index
  max 0 (min prior 0 - min (prior + qty*(x.price-limit)) 0)

def extra (others : Int) (x : Row) (qty : Int) :=
  let next := ((x.leg.q + qty).natAbs : Int)*x.price*x.initial
  max 0 (rounded (others + next) - rounded (others + requirement x))

def risk (others : Int) (x : Row) (qty limit : Int) :=
  extra others x qty + atoms (delta x qty limit)

theorem mark : claim (preview x qty limit realized).leg x.price x.index =
    claim x.leg x.price x.index + qty*(x.price-limit) := by
  simp only [preview,trade,claim,Int.add_mul,Int.mul_sub]
  omega

theorem loss :
    max 0 (eligible funded reserved (pre ++ x::post) -
      eligible funded reserved (pre ++ preview x qty limit realized::post)) = delta x qty limit := by
  simp only [eligible,List.map_append,List.sum_append,List.map_cons,List.sum_cons]
  have h : negative (preview x qty limit realized) =
      min (claim x.leg x.price x.index + qty*(x.price-limit)) 0 := by
    change min (claim (preview x qty limit realized).leg x.price x.index) 0 = _
    rw [mark]
  rw [h,delta,negative]
  omega

def others (pre post : List Row) := (pre.map requirement).sum + (post.map requirement).sum

theorem margin : initial (pre ++ x::post) = rounded (others pre post + requirement x) := by
  simp only [initial,rounded,others,List.map_append,List.sum_append,List.map_cons,List.sum_cons]
  rw [show (pre.map requirement).sum + (requirement x + (post.map requirement).sum) =
    (pre.map requirement).sum + (post.map requirement).sum + requirement x by omega]

theorem exactRisk :
    max 0 (initial (pre ++ preview x qty limit realized::post) - initial (pre ++ x::post)) +
      atoms (max 0 (eligible funded reserved (pre ++ x::post) -
        eligible funded reserved (pre ++ preview x qty limit realized::post))) =
    risk (others pre post) x qty limit := by
  rw [loss,margin,margin]
  rfl

theorem lossCeiling :
    let n := delta x qty limit
    0 ≤ atoms n ∧ n ≤ atoms n * unit ∧ (atoms n - 1)*unit < n := by
  have h : 0 ≤ delta x qty limit := Int.le_max_left _ _
  simp only [atoms,unit,Rivalt.Cash.scale]
  omega

theorem nonnegative (w : Int) : 0 ≤ risk w x qty limit :=
  Int.add_nonneg (Int.le_max_left _ _) lossCeiling.1

end Program.RestingPrice
