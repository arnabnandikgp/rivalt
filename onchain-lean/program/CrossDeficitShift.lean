import CrossDeficitShiftStep

namespace Program.CrossDeficitShift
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

def Hole (s : SvmState) (p count fuel : Ptr) (ls : List Nat) (v : UInt32) :=
  ∃ i t, shift p count v.toUInt64 fuel s = .ok i t ∧ i.toNat ≤ ls.length ∧
    Vector (t.writeU32 (p+4*i) v) p (addMarket v.toNat ls) ∧
    Written s (t.writeU32 (p+4*i) v) p (ls.length+1)

theorem finish (h : Vector s p ls) (size : count.toNat = ls.length)
    (room : p.toNat+4*(ls.length+1) < 2^64)
    (complete : shift p count v.toUInt64 fuel s = .ok count s)
    (last : ∀ a ∈ ls, a < v.toNat) : Hole s p count fuel ls v := by
  refine ⟨count,s,complete,Nat.le_of_eq size,?_⟩
  rw [CrossDeficitShiftStep.elem,size,CrossDeficitShiftStep.back last]
  exact ⟨CrossDeficitVector.push h room _,CrossDeficitVector.write s v room⟩

theorem moved (h : Vector s p (ls++[n]))
    (size : count.toNat = ls.length+1) (cap : count.toNat ≤ fuel.toNat)
    (room : p.toNat+4*(ls.length+1+1) < 2^64) (lt : v.toNat < n)
    (inner : Hole (s.writeU32 (ptr p (ls.length+1)) (s.readU32 (ptr p ls.length)))
      p (count-1) (fuel-1) ls v) :
    Hole s p count fuel (ls++[n]) v := by
  let prev := s.readU32 (ptr p ls.length)
  have atPrev : prev.toNat = n := CrossDeficitVector.last h
  obtain ⟨k,t,run,bound,out,frame⟩ := inner
  refine ⟨k,t,?_,by simp only [List.length_append,List.length_singleton];omega,?_⟩
  · rw [CrossDeficitShiftStep.step h size cap room,ite_eq_right (by omega),run]
  · rw [CrossDeficitShiftStep.front lt,List.length_append,List.length_singleton]
    refine ⟨CrossDeficitVector.append out ?_ ?_,(CrossDeficitVector.write s prev room).after frame
      (by omega)⟩
    · rwa [CrossDeficitHolds.length]
    · rw [CrossDeficitHolds.length]
      have := addr (p:=p) (i:=ls.length+1) (by omega)
      rw [frame.read (by omega) (.inr (by omega)),MemBytes.readU32_writeU32_self,atPrev]

theorem shifted (h : Vector s p ls) (size : count.toNat = ls.length)
    (cap : count.toNat ≤ fuel.toNat) (room : p.toNat+4*(ls.length+1) < 2^64)
    (order : ls.Pairwise (· < ·)) (new : v.toNat ∉ ls) : Hole s p count fuel ls v := by
  induction ls using CrossDeficitShiftStep.snoc generalizing s count fuel with
  | nil =>
    apply finish h size room _ (by simp)
    have empty := (zero count).mpr size
    subst count
    rw [shift]
    split <;> simp
  | step ys n ih =>
    simp only [List.length_append,List.length_singleton] at size room
    obtain ⟨ordered,_,lower⟩ := List.pairwise_append.mp order
    have small (a : Nat) (ha : a ∈ ys) := lower a ha n (by simp)
    by_cases lt : n < v.toNat
    · apply finish h (by simpa using size) (by simpa using room)
      · rw [CrossDeficitShiftStep.step h size cap room,ite_eq_left lt]
      · intro a mem
        rcases List.mem_append.mp mem with earlier|here
        · exact Nat.lt_trans (small a earlier) lt
        · rwa [List.mem_singleton.mp here]
    · simp only [List.mem_append,List.mem_singleton,not_or] at new
      apply moved h size cap room (by omega)
      have wide := CrossDeficitVector.push h (by simpa using room) (s.readU32 (ptr p ys.length))
      rw [List.length_append,List.length_singleton] at wide
      exact ih (CrossDeficitVector.cut (CrossDeficitVector.cut wide))
        (by rw [less count (by omega)];omega)
        (by rw [less count (by omega),less fuel (by omega)];omega)
        (by omega) ordered new.1

end Program.CrossDeficitShift
