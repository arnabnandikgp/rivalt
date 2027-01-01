import CancelKeeperTotals
import CancelHealth
import PlacementAppend

namespace Program.CancelKeeperBalance
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Portfolio (Row quantum unit)
open PlacementPreview (sound)
open CollectContribution (gross price)
variable {x : Row} {xs : List Row} {cash : Nat}

open PlacementArea (Space Frame Layout)
open WideMemory (value)
open WideDivide (pack)
open CollectSequence (bind)
open CancelHealth (equity exposed weight weights claim breach)
variable {s t : SvmState} {p a slot n m r : Ptr} {short : Bool}

structure Balance (s : SvmState) (p : Ptr) (cash : Nat) (xs : List Row) : Prop where
  weighted : value s p = weights xs
  net : value s (p+48) = pack (equity cash xs)

structure Input (s : SvmState) (p slot a n m r : Ptr) (short : Bool) (x : Row) : Prop where
  area : Layout p slot a
  fields : PlacementClaim.Fields s slot a x
  size : n.toNat = x.leg.q.natAbs
  sign : short = true ↔ x.leg.q < 0
  price : m.toNat = CollectContribution.price x
  rate : r.toNat = x.maintenance.toNat

theorem Input.scaled (data : Input s p slot a n m r short x) (ok : sound x = true) :
    (m.toNat : Int)*quantum = x.price := by
  have rates := (PlacementPreview.soundIff.mp ok).2
  unfold CollectRow.Rates quantum at rates
  rw [data.price]
  unfold CollectContribution.price quantum
  omega

theorem cashValue (amount : Ptr) :
    amount.toNat*1000000000000 = pack (equity amount.toNat []) := by
  have cap : amount.toNat*1000000000000 < 2^128 := by have := amount.toNat_lt;omega
  have upper : ((amount.toNat*1000000000000 : Nat) : Int) < 2^128 := Int.ofNat_lt.mpr cap
  simp only [equity,List.map_nil,List.sum_nil,Int.add_zero]
  change _ = pack ((amount.toNat : Int)*((1000000000000 : Nat) : Int))
  rw [← Int.natCast_mul,pack,Int.emod_eq_of_lt (Int.natCast_nonneg _) upper,Int.toNat_natCast]

theorem reset (s : SvmState) (h : Space p) (amount : Ptr) :
    ∃ t, CancelKeeperTotals.start p amount s = .ok () t ∧ Frame s t p ∧
      Balance t p amount.toNat [] := by
  obtain ⟨u,a1,first⟩ := WideOperation.set s (h.fit 0) 0 0
  obtain ⟨t,a2,last⟩ := WideOperation.product u (h.fit 3) amount 1000000000000
  erw [CancelKeeperTotals.start,bind a1]
  refine ⟨t,a2,(h.step 0 first).thenDo (h.step 3 last),
    (last.other (h.fit 0) (h.sep 3 0)).trans first.eq,?_⟩
  exact last.eq.trans (cashValue amount)

theorem step (h : Space p) (data : Input s p slot a n m r short x)
    (before : Balance s p cash xs) (ok : ∀ y ∈ x::xs, sound y = true) (len : (x::xs).length ≤ 16) :
    ∃ t, CancelKeeperTotals.append p slot a n m r short s = .ok () t ∧ Frame s t p ∧
      Balance t p cash (x::xs) := by
  have good := ok x (by simp)
  have weightEq : n.toNat*m.toNat*r.toNat = weight x := by
    rw [data.size,data.price,data.rate];rfl
  have bound := (CancelHealth.row good).1
  obtain ⟨u,a1,w⟩ := PlacementMark.weight s (h.fit 5) n m r (by omega)
  rw [weightEq] at w
  obtain ⟨v,a2,mm⟩ := WideOperation.add u (h.fit 0) p (p+80)
  have cap : weights (x::xs) < 2^128 := by have := (CancelHealth.many ok).1;omega
  have more : weights (x::xs) = weights xs + weight x := by simp [weights,Nat.add_comm]
  have old : value u p = weights xs := (w.other (h.fit 0) (h.sep 5 0)).trans before.weighted
  have inc : value u (p+80) = weight x := w.eq
  rw [old,inc,← more,Nat.mod_eq_of_lt cap] at mm
  have first := (h.step 5 w).thenDo (h.step 0 mm)
  obtain ⟨y,a3,c⟩ := PlacementClaim.run data.area.below (first.fields data.area data.fields)
    (data.scaled good) data.size data.sign
  have prior : value y (p+48) = pack (equity cash xs) :=
    (c.other (h.fit 3) (h.sep 4 3)).trans ((mm.other (h.fit 3) (h.sep 0 3)).trans
      ((w.other (h.fit 3) (h.sep 5 3)).trans before.net))
  have next : equity cash (x::xs) = equity cash xs + Rivalt.Risk.claim x.leg x.price x.index := by
    simp only [equity,List.map_cons,List.sum_cons,claim];omega
  obtain ⟨t,a4,net⟩ := WideOperation.add y (h.fit 3) (p+48) (p+64)
  erw [prior,c.eq,FundSigned.sum,← next] at net
  refine ⟨t,?_,(first.thenDo (h.step 4 c)).thenDo (h.step 3 net),
    ⟨(net.other (h.fit 0) (h.sep 3 0)).trans ((c.other (h.fit 0) (h.sep 4 0)).trans mm.eq),
      net.eq⟩⟩
  erw [CancelKeeperTotals.append,bind a1,bind a2,bind a3]
  exact a4

end Program.CancelKeeperBalance
