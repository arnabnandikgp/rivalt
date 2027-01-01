import MakerManageFields
import LaneEndField

namespace Program.LaneControlWire
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MakerInitRule (part)

def selector : Bytes := [156,210,19,109,245,5,43,57]

/-- Only the outer clearing call carries the expected depth. The inner
producer call carries the owner's expected epoch, curve, updater and expiry. -/
def payload (msg : Bytes) :=
  MakerManageRule.selector ++ part msg 8 8 ++ part msg 24 469

def depth (msg : Bytes) := read msg 16 8

structure Mapped (msg inner : Bytes) : Prop where
  length : inner.length = 485
  tag : inner.take 8 = MakerManageRule.selector
  epoch : part inner 8 8 = part msg 8 8
  curve : part inner 16 429 = part msg 24 429
  delegation : part inner 445 40 = part msg 453 40

variable {msg inner : Bytes}

theorem map (wide : 493 ≤ msg.length) : Mapped msg (payload msg) := by
  have tag : MakerManageRule.selector.length = 8 := rfl
  let a := part msg 8 8
  let b := part msg 24 469
  have la : a.length = 8 := by simp [a,part];omega
  have lb : b.length = 469 := by simp [b,part];omega
  have eq : payload msg = MakerManageRule.selector ++ (a ++ b) := List.append_assoc _ _ _
  rw [eq]
  constructor
  · simp [tag,la,lb]
  · rw [List.take_append_of_le_length (by omega),List.take_of_length_le (by omega)]
  · unfold part
    rw [List.drop_append_of_le_length (by omega)]
    simp [tag,List.drop_eq_nil_of_le,la]
    rfl
  · simp (disch := simp [tag,la]) [part,List.drop_append,List.drop_eq_nil_of_le,tag,b,List.take_take]
  · simp (disch := simp [tag,la]) [part,List.drop_append,List.drop_eq_nil_of_le,tag,la,b,List.drop_take,List.take_take]

theorem epoch (shape : Mapped msg inner) : read inner 8 8 = read msg 8 8 :=
  congrArg decode shape.epoch

theorem suffix (wide : 493 ≤ msg.length) (extra : Bytes) :
    payload (msg ++ extra) = payload msg ∧ depth (msg ++ extra) = depth msg := by
  have fixed (i n : Nat) (fits : i+n ≤ msg.length) :
      part (msg ++ extra) i n = part msg i n := by
    unfold part
    rw [List.drop_append_of_le_length (by omega),List.take_append_of_le_length (by simp;omega)]
  exact ⟨by rw [payload,fixed 8 8 (by omega),fixed 24 469 (by omega)];rfl,
    congrArg decode (fixed 16 8 (by omega))⟩

end Program.LaneControlWire
