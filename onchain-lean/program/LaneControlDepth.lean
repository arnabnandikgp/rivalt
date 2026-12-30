import LaneControlWire

namespace Program.LaneControlDepth
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneEndField (len same store)
open LaneEndWire (set)
open LaneControlWire (depth)
variable {lane : Raw} {msg : Bytes} {i n : Nat}

abbrev clear (lane : Raw) (msg : Bytes) :=
  read lane.data 158 8 = depth msg ∧ read lane.data 150 8 = 0

abbrev room (lane : Raw) :=
  read lane.data 158 8 + 1 < 2^64 ∧ read lane.data 166 8 + 1 < 2^64

def advance (lane : Raw) :=
  set (set lane 158 8 (read lane.data 158 8+1)) 166 8 (read lane.data 166 8+1)

def transition (lane : Raw) (msg : Bytes) (published : Bool) :=
  if decide (clear lane msg) && published && decide (room lane) then some (advance lane) else none

theorem decision (published : Bool) (out : Raw) :
    transition lane msg published = some out ↔
    clear lane msg ∧ published = true ∧ room lane ∧ out = advance lane := by
  simp [transition,and_assoc]
  grind

theorem denied (published : Bool) :
    transition lane msg published = none ↔
    ¬clear lane msg ∨ published = false ∨ ¬room lane := by
  simp [transition]
  grind

variable (size : lane.data.length = 191)
include size

theorem fixed (apart : i+n ≤ 158 ∨ 174 ≤ i) :
    read (advance lane).data i n = read lane.data i n := by
  have d : 158+8 ≤ lane.data.length := by omega
  rw [advance,same (by rw [len d];omega) (by omega),same d (by omega)]

theorem depthOnly (ready : clear lane msg) (fits : room lane) :
    (advance lane).data.length = 191 ∧
    read (advance lane).data 158 8 = depth msg+1 ∧
    read (advance lane).data 166 8 = read lane.data 166 8+1 ∧
    read (advance lane).data 142 8 = read lane.data 142 8 ∧
    read (advance lane).data 150 8 = 0 ∧
    read (advance lane).data 174 8 = read lane.data 174 8 ∧
    read (advance lane).data 182 8 = read lane.data 182 8 ∧
    byte (advance lane) 190 = byte lane 190 := by
  have d : 158+8 ≤ lane.data.length := by omega
  have a : 166+8 ≤ (set lane 158 8 (read lane.data 158 8+1)).data.length := by rw [len d];omega
  refine ⟨?_,?_,?_,fixed size (.inl (by decide)),(fixed size (.inl (by decide))).trans ready.2,
    fixed size (.inr (by decide)),fixed size (.inr (by decide)),?_⟩
  · rw [advance,len a,len d,size]
  · rw [advance,same a (.inl (by decide)),store d fits.1,ready.1]
  · rw [advance,store a fits.2]
  · rw [byte,byte,fixed size (.inr (by decide))]

theorem stale (ready : clear lane msg) (fits : room lane) : ¬clear (advance lane) msg := by
  have updated := (depthOnly size ready fits).2.1
  intro again
  have unchanged := again.1
  omega

end Program.LaneControlDepth
