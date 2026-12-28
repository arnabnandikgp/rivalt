import CollectRowFinal
import CollectPayLoop

namespace Program.CollectSeries
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge

/-! Expose the exact for-in loop in the host preparation. This
uses the same rows in the same order, without any filtering. -/
def project (st : Cross.Stage) (i : Nat) (y : Collection) : Cross.Stage :=
  {st with margin := Cross.updateSlot st.margin i y.position}

def one (r : Runtime) (dir : RiskWire.Directory) (c : Context)
    (item : Nat × Row × Collection) (st : Cross.Stage) : Option (ForInStep Cross.Stage) := do
  let (i,x,y) := item
  let keys ← dir c.domainId x.market
  let out ← Cross.credit r c.domain.key c.margin.key st keys x y
  return .yield (project out i y)

def sweep (r : Runtime) (dir : RiskWire.Directory) (c : Context)
    (st : Cross.Stage) (i : Nat) (xs : List Row) (ys : List Collection) :=
  forIn (((xs.zip ys).zipIdx i).map (fun e => (e.2,e.1.1,e.1.2))) st (one r dir c)

def initial (m : Raw) (xs : List Raw) : Cross.Stage := ⟨m,xs,[],[]⟩

theorem exact (r : Runtime) (dir : RiskWire.Directory) (now : RiskWire.Clock)
    (q : Input) (m : Raw) (xs : List Raw) :
    Cross.prepare r dir now q m xs = (do
      let c := q.context
      let n := Wire.read m.data 150 4
      guard (CashAccounts.check r c && q.withdraw && byte m 78 == 1 && byte m 79 == 0 &&
        n ≤ 16 && word m (154+96*n) == 0 && xs.length ≤ 64)
      let rows ← (List.range n).mapM (Cross.inputs r dir now c m xs)
      let (a,ys) ← Portfolio.plan q.balances.funds.cash.toNat (word m 91).toNat q.amount.toNat rows
      let balances ← Cross.collect q.balances a
      guard (ys.length == n)
      let st ← sweep r dir c (initial m xs) 0 rows ys
      guard (Cross.accountSet xs st.used)
      return (balances,st)) := by
  unfold Cross.prepare sweep one initial project
  rfl

def run (e : Env) (dir : RiskWire.Directory) (c : Context) (st : Cross.Stage)
    (i total prior : Nat) (xs : List Row) :=
  sweep e.runtime dir c st i xs (distribute total prior xs)

variable {e : Env} {dir : RiskWire.Directory} {c : Context} {i total prior : Nat}
    {st : Cross.Stage} {xs : List Row} {x : Row} {keys : RiskWire.Keys}

theorem empty (e : Env) (dir : RiskWire.Directory) (c : Context) (st : Cross.Stage)
    (i total prior : Nat) : run e dir c st i total prior [] = some st := rfl

theorem next (lookup : dir c.domainId x.market = some keys) :
    run e dir c st i total prior (x :: xs) =
      (Cross.credit e.runtime c.domain.key c.margin.key st keys x (paymentAt total prior x)).bind
        (fun a => run e dir c (project a i (paymentAt total prior x)) (i+1)
          total (prior+(due x).toNat) xs) := by
  unfold run sweep
  rw [CollectCharge.row,List.zip_cons_cons,List.zipIdx_cons,List.map_cons,List.forIn_cons]
  have pos : 0 ≤ due x := Int.le_max_left _ _
  simp only [Int.natCast_add,Int.toNat_of_nonneg pos,one,lookup,paymentAt]
  simp [Option.bind_eq_bind,Option.bind_assoc]

end Program.CollectSeries
