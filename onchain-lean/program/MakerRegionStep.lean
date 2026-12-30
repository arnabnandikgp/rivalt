import MakerRegionPrice

namespace Program.MakerRegionStep
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerShape
variable {x : Bytes} {k i base count : Nat} {s t : SvmState}
    {p first stop amount slope previous index size lastPrice : Ptr}

open MakerRegionPrice

abbrev baseWord (p index : Ptr) := p + index*24

def initial (s : SvmState) (p index : Ptr) :=
  if index == 0 then 0 else s.readU64 (baseWord p index-24)

def compute (first stop offset slope previous index size : Ptr) : Option Ptr :=
  if index >= size then
    if stop == 0 && offset == 0 && slope == 0 then some previous else none
  else if tests first stop offset slope previous then
    let n := price first stop offset slope
    if decide (n <= 1000000) then some n else none
  else none

def value (s : SvmState) (p size index previous : Ptr) :=
  let ptr := baseWord p index
  compute (initial s p index) (s.readU64 ptr) (s.readU64 (ptr+8)) (s.readU64 (ptr+16))
    previous index size

def result (s : SvmState) : Option Ptr → SvmStep Ptr
  | none => .err 6004 s
  | some n => .ok n s

theorem finish (s : SvmState) (a b : Bool) (n : Ptr) :
    result s (if a then (if b then some n else none) else none) =
    (do
      SolanaM.require a 6004
      SolanaM.require b 6004
      return n : SolanaM Ptr) s := by
  cases a <;> cases b <;> rfl

theorem load : MakerCurve.region p size index previous s =
    result s (value s p size index previous) := by
  simp only [MakerCurve.region,value,compute,initial,baseWord,tests,price,Bind.bind,SolanaM.bind,
    loadU64,rawLoadU64,UInt64.add_zero,Pure.pure,SolanaM.require]
  split
  · split <;> rfl
  · split <;> simp only [SolanaM.bind,SolanaM.pure]
    all_goals symm; exact finish s _ _ _

end Program.MakerRegionStep
