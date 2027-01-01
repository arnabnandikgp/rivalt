import CrossDeficitVector

namespace Program.CrossDeficitShiftStep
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
open CrossDeficitWords (Vector ptr)
variable {s t u : SvmState} {p q : Ptr} {ls : List Nat} {v : UInt32} {i n : Nat}
open CrossDeficitPlan (addMarket)
open CrossDeficitVector (Written addr)
open CrossDeficitWords (zero less)
open CrossDeficitHold (shift)
open CollectSequence (bind)
variable {count fuel : Ptr}

theorem snoc {P : List Nat → Prop} (nil : P [])
    (step : ∀ xs a, P xs → P (xs++[a])) (ls : List Nat) : P ls := by
  have rev (ys : List Nat) : P ys.reverse := by
    induction ys with
    | nil => exact nil
    | cons a l ih =>
      rw [List.reverse_cons]
      exact step l.reverse a ih
  simpa using rev ls.reverse

theorem front (gt : i < n) :
    addMarket i (ls++[n]) = addMarket i ls ++ [n] := by
  induction ls with
  | nil => simp [addMarket,Nat.not_lt.mpr (Nat.le_of_lt gt)]
  | cons a l ih =>
    simp only [List.cons_append,addMarket]
    split <;> simp only [ih,List.cons_append]

theorem back (all : ∀ a ∈ ls, a < i) : addMarket i ls = ls ++ [i] := by
  induction ls with
  | nil => rfl
  | cons a l ih =>
    rw [addMarket,ite_eq_left (all a (by simp)),ih (fun b h => all b (by simp [h]))]
    rfl

theorem elem (p n : Ptr) : p+4*n = ptr p n.toNat := by
  rw [ptr,UInt64.ofNat_mul,UInt64.ofNat_toNat]
  rfl

theorem successor (p : Ptr) (i : Nat) : ptr p i+4 = ptr p (i+1) := by
  rw [ptr,ptr,Nat.mul_add,Nat.mul_one,UInt64.ofNat_add,UInt64.add_assoc]
  rfl

theorem step (h : Vector s p (ls++[n]))
    (size : count.toNat = ls.length+1) (cap : count.toNat ≤ fuel.toNat)
    (room : p.toNat+4*(ls.length+1+1) < 2^64) (v : UInt32) :
    shift p count v.toUInt64 fuel s =
      if n < v.toNat then .ok count s
      else shift p (count-1) v.toUInt64 (fuel-1)
        (s.writeU32 (ptr p (ls.length+1)) (s.readU32 (ptr p ls.length))) := by
  have used : count ≠ 0 := fun e => by rw [(zero count).mp e] at size;omega
  have more : fuel ≠ 0 := fun e => by rw [(zero fuel).mp e] at cap;omega
  have atPrev := addr (p:=p) (i:=ls.length) (by omega)
  have lo := h.low
  have prev : p+4*(count-1) = ptr p ls.length := by
    rw [elem,less count (by omega),size,Nat.add_sub_cancel]
  have valid : inputAddr (ptr p ls.length) 8 s = .ok (ptr p ls.length) s :=
    inputAddr_ok (room:=8) (by omega) (by change (ptr p ls.length).toNat+8 < 2^64;omega) _
  have test : (s.readU32 (ptr p ls.length)).toUInt64 < v.toUInt64 ↔ n < v.toNat := by
    rw [UInt64.lt_iff_toNat_lt,UInt32.toNat_toUInt64,UInt32.toNat_toUInt64,
      CrossDeficitVector.last h]
  have put (x : UInt32) : storeU32 (ptr p ls.length) 4 x s =
      .ok () (s.writeU32 (ptr p (ls.length+1)) x) := by rw [← successor];rfl
  rw [shift,dite_eq_right more]
  simp only [beq_iff_eq,used,ite_false,prev]
  rw [bind valid,bind (RouteRule.intLoad ..)]
  simp only [UInt64.add_zero,test]
  split
  · rfl
  · rw [bind (put _)]

end Program.CrossDeficitShiftStep
