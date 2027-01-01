import LaneCashBound

namespace Program.LaneCashCapacity
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneEndCredit (unit limit)
open LaneCashHealth (normal stress unpaid funded Policy)
open LaneCashDebt (charge used)
open LaneCashMove (Funds post)
open Portfolio (Row due)
open WideMemory (value Fits Apart Stored)
variable {s t u : SvmState} {ctx ip n : Ptr} {x : Row} {p : Policy} {m : Funds}

open LaneCashBound (Totals)

def atoms (ctx c h d a : Ptr) : SolanaM (Ptr × Ptr) := do
  SolanaM.require (d <= c && a <= c-d) 6012
  let left := c-d-a
  let i ← Collect.ceiling (ctx+96) 10000000000
  let b ← Collect.ceiling (ctx+80) 10000000000
  SolanaM.require (h <= left && i <= left-h && b <= left-h-i) 6012
  return (left,left-h-i-b)

theorem two (c d a : Ptr) :
    (d ≤ c ∧ a ≤ c-d) ↔ d.toNat+a.toNat ≤ c.toNat := by
  by_cases hd : d ≤ c
  · rw [and_iff_right hd,UInt64.le_iff_toNat_le,UInt64.toNat_sub_of_le _ _ hd]
    have := UInt64.le_iff_toNat_le.mp hd
    omega
  · simp only [hd,false_and,false_iff]
    have := mt UInt64.le_iff_toNat_le.mpr hd
    omega

theorem three (c h i b : Ptr) :
    ((h ≤ c ∧ i ≤ c-h) ∧ b ≤ c-h-i) ↔ h.toNat+i.toNat+b.toNat ≤ c.toNat := by
  rw [two]
  by_cases k : h.toNat+i.toNat ≤ c.toNat
  · obtain ⟨x,y⟩ := (two c h i).mpr k
    rw [and_iff_right k,UInt64.le_iff_toNat_le,UInt64.toNat_sub_of_le _ _ y,
      UInt64.toNat_sub_of_le _ _ x]
    omega
  · omega

theorem paid (c h d a i b : Ptr) (ok : d.toNat+a.toNat+h.toNat+i.toNat+b.toNat ≤ c.toNat) :
    (c-d-a).toNat = c.toNat-d.toNat-a.toNat ∧
    (c-d-a-h-i-b).toNat = c.toNat-d.toNat-a.toNat-h.toNat-i.toNat-b.toNat := by
  obtain ⟨dx,ax⟩ := (two c d a).mpr (by omega)
  have y : (c-d-a).toNat = c.toNat-d.toNat-a.toNat := by
    rw [UInt64.toNat_sub_of_le _ _ ax,UInt64.toNat_sub_of_le _ _ dx]
  obtain ⟨⟨hx,ix⟩,bx⟩ := (three (c-d-a) h i b).mpr (by omega)
  exact ⟨y,by rw [UInt64.toNat_sub_of_le _ _ bx,UInt64.toNat_sub_of_le _ _ ix,
    UInt64.toNat_sub_of_le _ _ hx,y]⟩

theorem test (s : SvmState) (ctx c h d a : Ptr) (i b : Nat)
    (one : Collect.ceiling (ctx+96) 10000000000 s = CollectCeiling.answer s i)
    (two' : Collect.ceiling (ctx+80) 10000000000 s = CollectCeiling.answer s b) :
    atoms ctx c h d a s =
      if d.toNat+a.toNat+h.toNat+i+b ≤ c.toNat then
        .ok (UInt64.ofNat (c.toNat-d.toNat-a.toNat),
          UInt64.ofNat (c.toNat-d.toNat-a.toNat-h.toNat-i-b)) s
      else .err 6012 s := by
  have range := c.toNat_lt
  simp only [atoms,Bind.bind,SolanaM.bind,SolanaM.require,
    Pure.pure,Bool.and_eq_true,decide_eq_true_eq]
  simp only [two c d a]
  by_cases hd : d.toNat+a.toNat ≤ c.toNat
  · obtain ⟨dx,ax⟩ := (two c d a).mpr hd
    rw [ite_eq_left hd]
    simp only [SolanaM.pure,one,CollectCeiling.answer]
    by_cases hi : i < 2^64
    · simp only [hi,ite_true,two',CollectCeiling.answer]
      by_cases hb : b < 2^64
      · have vi : (UInt64.ofNat i).toNat = i := Nat.mod_eq_of_lt hi
        have vb : (UInt64.ofNat b).toNat = b := Nat.mod_eq_of_lt hb
        simp only [hb,ite_true,three,vi,vb,UInt64.toNat_sub_of_le _ _ ax,
          UInt64.toNat_sub_of_le _ _ dx]
        by_cases ok : d.toNat+a.toNat+h.toNat+i+b ≤ c.toNat
        · obtain ⟨left,rest⟩ := paid c h d a (UInt64.ofNat i) (UInt64.ofNat b) (by omega)
          rw [vi,vb] at rest
          rw [ite_eq_left (by omega),ite_eq_left ok,← rest,← left]
          simp [SolanaM.pure]
        · rw [ite_eq_right (by omega),ite_eq_right ok]
          rfl
      · rw [ite_eq_right hb,ite_eq_right (by omega)]
    · rw [ite_eq_right hi,ite_eq_right (by omega)]
  · rw [ite_eq_right hd, ite_eq_right (by omega)]
    rfl

end Program.LaneCashCapacity
