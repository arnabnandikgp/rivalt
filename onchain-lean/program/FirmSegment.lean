import FirmWalk

namespace Program.FirmSegment
open Venue Wire
open LeanSVM LeanSVM.Verify OwnerImage MakerRegionInput FirmSurface
variable {x : Bytes} {k i count n : Nat} {s : SvmState}
    {p first stop offset slope previous index family : Ptr}

open FirmWalk

def Matches (s : SvmState) (act : Ptr → SolanaM Ptr) (spec : Nat → Option Nat) :=
  ∀ v : Ptr, (spec v.toNat = none ∧ act v s = .err 6014 s) ∨
    ∃ w : Ptr, spec v.toNat = some w.toNat ∧ act v s = .ok w s

def base (p index : Ptr) := p+12*index

def initial (s : SvmState) (p index : Ptr) :=
  if index == 0 then 0 else s.readU32 (base p index-12)

def tests (a b c d v family : Ptr) :=
  a < b && b <= 100000000 && v <= c && (family != 1 || d == 0)

def amount (a b c d : Ptr) := c + d * (b-a-1)

def cell (s : SvmState) (p index previous family : Ptr) :=
  let a := (initial s p index).toUInt64
  let q := base p index
  let b := (s.readU32 q).toUInt64
  let c := (s.readU32 (q+4)).toUInt64
  let d := (s.readU32 (q+8)).toUInt64
  (tests a b c d previous family,amount a b c d)

theorem load {count : Ptr} (used : index < count) :
    FirmInstall.segment p count index previous family s =
      (do
        SolanaM.require (cell s p index previous family).1 6014
        return (cell s p index previous family).2 : SolanaM Ptr) s := by
  simp only [FirmInstall.segment,cell,initial,base,tests,amount,Bind.bind,SolanaM.bind,
    loadU32,UInt64.add_zero,Pure.pure,SolanaM.pure,
    ite_eq_right (UInt64.not_le.mpr used)]
  split <;> rfl

theorem price (ok : tests first stop offset slope previous family)
    (offset32 : offset.toNat < 2^32) (slope32 : slope.toNat < 2^32) :
    (amount first stop offset slope).toNat =
      offset.toNat + slope.toNat * (stop.toNat - 1 - first.toNat) := by
  simp only [tests,Bool.and_eq_true,decide_eq_true_eq] at ok
  have gt := UInt64.lt_iff_toNat_lt.mp ok.1.1.1
  have cap : stop.toNat ≤ 100000000 := UInt64.le_iff_toNat_le.mp ok.1.1.2
  have prod := Nat.mul_le_mul (Nat.le_of_lt slope32)
    (show stop.toNat-first.toNat-1 ≤ 100000000 by omega)
  have diff := UInt64.toNat_sub_of_le stop first (UInt64.le_iff_toNat_le.mpr (by omega))
  have pos : (1:Ptr) ≤ stop-first := UInt64.le_iff_toNat_le.mpr (by rw [diff];change 1 ≤ _;omega)
  rw [amount,UInt64.toNat_add,UInt64.toNat_mul,UInt64.toNat_sub_of_le _ _ pos,diff,
    show (1:Ptr).toNat = 1 by rfl,Nat.mod_eq_of_lt (by omega),Nat.mod_eq_of_lt (by omega),
    show stop.toNat-first.toNat-1 = stop.toNat-1-first.toNat by omega]

end Program.FirmSegment
