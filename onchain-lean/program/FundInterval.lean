import FundSigned

namespace Program.FundInterval
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundSpec

/-! Only the previous rate contributes. A delayed report cannot extend
coverage beyond the profile's hold interval. -/

def dt (c : Schedule) (now : Int) (a : Acc) := min (now-a.accepted).toNat c.hold

def Initial (a : Acc) := a.covered = 0 ∧ a.integral = 0

def Window (c : Schedule) (start now : Int) (a : Acc) :=
  start ≤ a.accepted ∧ a.accepted ≤ now ∧ (now-a.accepted).toNat < 2^32 ∧
  a.rate.natAbs ≤ 10^21 ∧ a.covered ≤ c.seconds

def Room (c : Schedule) (now : Int) (a : Acc) :=
  a.integral.natAbs ≤ 10^21*a.covered ∧ a.covered+dt c now a ≤ c.seconds

def Admitted (c : Schedule) (start now : Int) (a : Acc) :=
  if a.seq = 0 then Initial a else Window c start now a ∧ Room c now a

def total (c : Schedule) (now : Int) (a : Acc) : Int × Nat :=
  if a.seq = 0 then (0,0) else (a.integral + a.rate * dt c now a,a.covered+dt c now a)

theorem host (c : Schedule) (start now : Int) (a : Acc) (y : Int × Nat) :
    through c start now a = some y ↔ Admitted c start now a ∧ total c now a = y := by
  by_cases empty : a.seq = 0
  · simp [through,empty,guard,Option.bind_eq_some_iff,Admitted,total,Initial]
  · simp [through,empty,guard,Option.bind_eq_some_iff,Admitted,total,Window,Room,dt]
    grind

theorem bound {c : Schedule} {start now : Int} {a : Acc} {y : Int × Nat}
    (ok : through c start now a = some y) :
    y.1.natAbs ≤ 10^21*y.2 ∧ y.2 ≤ c.seconds := by
  obtain ⟨yes,rfl⟩ := (host ..).mp ok
  unfold Admitted at yes
  unfold total
  split
  · simp
  · rename_i h
    rw [ite_eq_right h] at yes
    refine ⟨?_,yes.2.2⟩
    have sum := Int.natAbs_add_le a.integral (a.rate * dt c now a)
    rw [Int.natAbs_mul,Int.natAbs_natCast] at sum
    rw [Nat.mul_add]
    exact Nat.le_trans sum (Nat.add_le_add yes.2.1 (Nat.mul_le_mul_right _ yes.1.2.2.2.1))

structure Timing (period lo hi : UInt64) (c : Schedule) (start now : Int) : Prop where
  seconds : period.toNat = c.seconds
  profile : (c.seconds = 60 ∧ c.hold = 10) ∨ (c.seconds = 3600 ∧ c.hold = 60)
  lower : (lo.toNat : Int) = start
  upper : (hi.toNat : Int) = now
  range : hi.toNat < 2^63

def elapsed (period last hi : UInt64) :=
  let hold : UInt64 := if period == 60 then 10 else 60
  if hi-last < hold then hi-last else hold

variable {period lo hi last : UInt64} {c : Schedule} {start now : Int} {a : Acc}

theorem window (h : Timing period lo hi c start now)
    (accepted : last.toBitVec.toInt = a.accepted) :
    (lo ≤ last ∧ last ≤ hi ∧ hi-last ≤ 0xffffffff ∧ a.rate.natAbs ≤ 10^21 ∧
      a.covered ≤ period.toNat) ↔ Window c start now a := by
  have x := h.lower
  have y := h.upper
  have z := h.range
  have v := last.toNat_lt
  have eq : last.toBitVec.toInt = if last.toNat < 2^63 then (last.toNat : Int)
      else (last.toNat : Int)-2^64 := by
        simp only [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec]
        omega
  rw [eq] at accepted
  rw [h.seconds,Window]
  simp only [UInt64.le_iff_toNat_le,show (0xffffffff:UInt64).toNat = 2^32-1 by rfl]
  by_cases le : last.toNat ≤ hi.toNat
  · rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr le)]
    split at accepted <;> omega
  · split at accepted <;> omega

theorem held (h : Timing period lo hi c start now)
    (accepted : last.toBitVec.toInt = a.accepted) (w : Window c start now a) :
    (elapsed period last hi).toNat = dt c now a := by
  have le := ((window h accepted).mpr w).2.1
  have range := h.range
  have small : last.toNat < 2^63 := Nat.lt_of_le_of_lt (UInt64.le_iff_toNat_le.mp le) range
  simp only [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec] at accepted
  have sign : (last.toNat : Int) = a.accepted := by omega
  have stop := h.upper
  have dif : (hi-last).toNat = (now-a.accepted).toNat := by
    rw [UInt64.toNat_sub_of_le _ _ le];omega
  have limit : (if period == 60 then (10:UInt64) else 60).toNat = c.hold := by
    have eq := h.seconds
    have p := h.profile
    simp only [beq_iff_eq,← UInt64.toNat_inj,show (60:UInt64).toNat = 60 by rfl]
    split <;> simp <;> omega
  simp only [elapsed,dt,UInt64.lt_iff_toNat_lt,dif,limit]
  split
  · exact dif.trans (Nat.min_eq_left (by omega)).symm
  · exact limit.trans (Nat.min_eq_right (by omega)).symm

end Program.FundInterval
