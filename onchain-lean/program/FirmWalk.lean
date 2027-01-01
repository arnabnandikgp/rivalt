import FirmTransitions
import MakerRegionInput

namespace Program.FirmWalk
open Venue Wire
open LeanSVM LeanSVM.Verify OwnerImage MakerRegionInput FirmSurface
variable {x : Bytes} {k i count n : Nat} {s : SvmState}
    {p first stop offset slope previous index family : Ptr}

def firstLot (x : Bytes) (k i : Nat) :=
  if i = 0 then 0 else (FirmDecode.segment x (k+12*(i-1))).stop

def next (x : Bytes) (k count i : Nat) (ladder : Bool) (v : Nat) :=
  if i < count then
    let r := FirmDecode.segment x (k+12*i)
    if accept ladder (firstLot x k i) v r then some (last r (firstLot x k i)) else none
  else some v

def walk (x : Bytes) (k count : Nat) (ladder : Bool) (i : Nat) (v : Nat) : Nat → Option Nat
  | 0 => some v
  | n+1 => (next x k count i ladder v).bind (fun w => walk x k count ladder (i+1) w n)

variable {ladder : Bool} {v : Nat}

theorem join (a b : Nat) : walk x k count ladder i v (a+b) =
    (walk x k count ladder i v a).bind (fun w => walk x k count ladder (i+a) w b) := by
  induction a generalizing i v with
  | zero => simp [walk]
  | succ a ih =>
    rw [Nat.succ_add,walk,walk,Option.bind_assoc]
    apply congrArg
    funext w
    rw [ih,show i+1+a=i+(a+1) by omega]

theorem padding (done : count ≤ i) : walk x k count ladder i v n = some v := by
  induction n generalizing i with
  | zero => rfl
  | succ n ih =>
    rw [walk,next,ite_eq_right (by omega : ¬ i < count)]
    exact ih (by omega)

theorem suffix (fit : i+n = count) :
    walk x k count ladder i v n = scan ladder (firstLot x k i) v
      ((List.range' i n).map fun j => FirmDecode.segment x (k+12*j)) := by
  induction n generalizing i v with
  | zero => rfl
  | succ n ih =>
    rw [walk,next,ite_eq_left (by omega : i < count),List.range'_succ,List.map_cons,scan]
    have start : firstLot x k (i+1) = (FirmDecode.segment x (k+12*i)).stop := by simp [firstLot]
    simp only [Nat.add_one]
    split
    · rw [Option.bind_some,← start]
      exact ih (by omega)
    · rfl

theorem exactSide (cap : count ≤ 64) :
    walk x k count ladder 0 0 64 = scan ladder 0 0 (FirmDecode.side x k count) := by
  have split := join (x := x) (k := k) (count := count) (ladder := ladder) (i := 0) (v := 0)
    count (64-count)
  rw [Nat.add_sub_of_le cap,suffix (Nat.zero_add count)] at split
  simp only [FirmDecode.side,List.range_eq_range',Nat.zero_add,firstLot,ite_true,padding (Nat.le_refl count)] at split ⊢
  simpa using split

end Program.FirmWalk
