import CrossDeficitDecision

namespace Program.CrossDeficitEligibility
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CrossDeficitDecision (checked approved)
open CrossDeficitPlan (Track first)
open CrossDeficitScan (discount)
variable {i : Nat} {a : Track}

structure Current (rt : Runtime) (slot : UInt64) (b : Bundle) (rest : List Row) (i : Nat)
    (x : Item) : Prop where
  addresses : ∃ key sk rk,
    (rt.find [Creation.seed "market",market b i]).map Prod.fst = some key ∧
    (rt.find [Creation.seed "mstate",market b i]).map Prod.fst = some sk ∧
    (rt.find [Creation.seed "risk_snap",did b,market b i]).map Prod.fst = some rk ∧
    lookup rest sk = some x.state ∧ lookup rest rk = some x.risk ∧ quote rt slot b i key x.state x.risk
  input : x.leg = CollectRates.row b.ma.raw x.risk.raw i
  valid : PlacementPreview.sound x.leg = true

theorem loaded (op : load rt slot b rest i = some x) : Current rt slot b rest i x := by
  simp only [load,Bind.bind,Option.bind_eq_some_iff,guard] at op
  obtain ⟨⟨key,k⟩,m,⟨sk,stb⟩,s,⟨rk,rb⟩,r,st,one,risk,two,_,good,done⟩ := op
  split at good
  · rename_i q
    cases done
    refine ⟨⟨key,sk,rk,by rw [m];rfl,by rw [s];rfl,by rw [r];rfl,one,two,q⟩,rfl,?_⟩
    obtain ⟨_,_,_,_,_,_,_,_,live,leg⟩ := q
    simp only [TradeDecision.outcome,Option.or_eq_none_iff,TradeDecision.price] at live
    exact PlacementPreview.soundIff.mpr ⟨leg,(CollectRates.valid ..).mp live.2.2⟩
  · contradiction

theorem projected {is : List Nat}
    (op : is.mapM (load rt slot b rest) = some xs) :
    xs.length = is.length ∧ ∀ i x, is[i]? = some i → xs[i]? = some x → Current rt slot b rest i x := by
  suffices h : xs.length = is.length ∧
      ∀ i j x, is[i]? = some j → xs[i]? = some x → Current rt slot b rest j x from
    ⟨h.1,fun i => h.2 i i⟩
  induction is generalizing xs with
  | nil =>
    simp at op
    subst xs
    simp
  | cons j js ih =>
    rw [List.mapM_cons] at op
    simp only [Bind.bind,Option.bind_eq_some_iff] at op
    obtain ⟨x,head,ys,tail,done⟩ := op
    cases done
    obtain ⟨size,index⟩ := ih tail
    refine ⟨by simp [size],?_⟩
    rintro (_|i) k y pos img
    · simp only [List.getElem?_cons_zero,Option.some.injEq] at pos img
      subst k y
      exact loaded head
    · exact index i k y pos img

theorem currentRows (ok : checked rt slot ix b rest xs) :
    xs.length = count b ∧ ∀ i, ∀ hi : i < xs.length, Current rt slot b rest i xs[i] := by
  obtain ⟨sz,sel⟩ := projected ok.2.1
  rw [List.length_range] at sz
  exact ⟨sz,fun i hi => sel i xs[i] (by simp [show i < count b by omega])
    (List.getElem?_eq_getElem hi)⟩

theorem all (ok : checked rt slot ix b rest xs) : ∀ x ∈ xs, PlacementPreview.sound x.leg = true := by
  intro x hx
  obtain ⟨i,hi,rfl⟩ := List.mem_iff_getElem.mp hx
  exact ((currentRows ok).2 i hi).valid

theorem discounts (valid : ∀ x ∈ xs, PlacementPreview.sound x.leg = true) :
    let withheld := (xs.map (discount a)).sum
    0 ≤ withheld ∧ withheld ≤ xs.length * (5*10^32 : Int) := by
  induction xs with
  | nil => simp
  | cons x xs ih =>
    have cap : (claim x).natAbs ≤ 5*10^32 := (PlacementMark.limits (valid x (by simp))).1
    have tail := ih (fun y hy => valid y (by simp [hy]))
    have bound : 0 ≤ discount a x ∧ discount a x ≤ 5*10^32 := by
      rw [discount]
      split <;> omega
    simp only [List.map_cons,List.sum_cons,List.length_cons,Int.natCast_add,Int.natCast_one,Int.add_mul]
    omega

theorem arithmetic (ok : approved rt slot ix b rest xs a) :
    (equity b xs).natAbs < 2^127 ∧ (surplus b xs).natAbs < 2^127 ∧
    (surplus b xs - a.withheld*10000).natAbs < 2^127 := by
  have valid : ∀ x ∈ xs.map (·.leg), PlacementPreview.sound x = true := by
    intro y hy
    obtain ⟨x,hx,rfl⟩ := List.mem_map.mp hy
    exact all ok.1 x hx
  obtain ⟨weights,exactWeight,claims⟩ := CancelHealth.many valid
  obtain ⟨lo,hi⟩ := discounts (a:=first b) (all ok.1)
  have mask := (CrossDeficitScan.exact ok.2.1 ok.1.2.2.2.2.1).2
  have sz := (currentRows ok.1).1
  have cap := ok.1.1.2.2.2.2.2.2.1
  have cash := ok.1.2.2.1
  rw [List.length_map] at weights claims
  rw [Portfolio.quantum,List.map_map] at exactWeight
  rw [surplus,equity,CancelHealth.equity,Portfolio.unit,mask]
  change _ = (xs.map (fun x => CancelHealth.maintenance x.leg)).sum at exactWeight
  simp only [first] at lo hi ⊢
  omega

end Program.CrossDeficitEligibility
