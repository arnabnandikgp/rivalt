import LaneEndAdvance

namespace Program.LaneEndReorder
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

variable {x : Raw} {i j n m : Nat}

theorem swap (v w : Nat) (apart : i+n ≤ j) (room : j+m ≤ x.data.length) :
    set (set x j m w) i n v = set (set x i n v) j m w := by
  simp only [LaneEndWire.set,LaneEndStore.swap x.data (encode n v) (encode m w) i j
    (by rw [width];exact apart) (by rw [width];exact room)]

theorem original (h : i+n ≤ x.data.length) : set x i n (read x.data i n) = x := by
  have eq := (Output.recover ((x.data.drop i).take n)).2
  have len : ((x.data.drop i).take n).length = n := by simp;omega
  rw [len] at eq
  have same : put x.data i (encode n (read x.data i n)) = x.data := by
    rw [put,width,Wire.read,eq,List.append_assoc,← List.drop_drop,List.take_append_drop,
      List.take_append_drop]
  simp only [LaneEndWire.set,same]

theorem replace (v w : Nat) (h : i+n ≤ x.data.length) :
    set (set x i n v) i n w = set x i n w := by
  have part := overwrite x.data (encode n v) i (by rw [width];exact h)
  simp only [width] at part
  have eq : put (put x.data i (encode n v)) i (encode n w) = put x.data i (encode n w) := by
    rw [put.eq_def (put x.data i (encode n v)),width,part.2.1,part.2.2.2,put.eq_def x.data i (encode n w),width]
  simp only [LaneEndWire.set,eq]

end Program.LaneEndReorder
