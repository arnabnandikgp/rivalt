import TickMemberRead

namespace Program.TickMemberTag
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage Portfolio
open TickMemberImage TickMemberFrame TickMemberWeight TickMemberRead

def tag (l : Rivalt.Risk.Leg) (orders : Bool) : UInt8 :=
  if orders then 2 else if l.q = 0 then 0 else 1

variable {s t : SvmState} {dst p r cash fraction width : Ptr} {l : Rivalt.Risk.Leg} {pending : Bool}

theorem head {b : UInt8} {xs : Bytes} (im : BytesAt t dst (b :: xs)) :
    t.readU8 dst = b := by
  have eq := im.data 0 (by simp)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at eq
  exact eq

theorem classification (im : Image s t dst cash fraction width l pending) :
    t.readU8 dst = tag l pending ∧ ∃ n, Frame s t dst n := by
  obtain ⟨_,h⟩ := im
  unfold tag
  split
  · split at h
    · exact ⟨head h.2,0,h.1⟩
    · contradiction
  · split at h
    · contradiction
    split
    · split at h
      · exact ⟨head h.2,0,h.1⟩
      · contradiction
    · split at h
      · contradiction
      exact ⟨head h.2.2,96,h.1⟩

theorem entry (h : Inputs s dst p r width fraction l pending)
    (op : Tick.memberImage dst p r cash width s = .ok () t) :
    t.readU8 dst = tag l pending ∧ t.readU64 (dst+75) = cash ∧
      (∀ j : Ptr, dst.toNat+83 ≤ j.toNat → t.mem j = s.mem j) := by
  have im := (decision h cash).2.2.1 t op
  obtain ⟨eq,n,f⟩ := classification im
  have above := h.space.above
  exact ⟨eq,im.1,fun j hi => f.keep j (by omega) (.inr hi)⟩

theorem same (x : Row) (a : Bool) :
    tag (ReleasePayment.credit x).position a = tag x.leg a := rfl

theorem indexed (l : Rivalt.Risk.Leg) (a : Bool) :
    tag l a = 1 ↔ a = false ∧ l.q ≠ 0 := by
  cases a <;> by_cases h : l.q = 0 <;> simp [tag,h]

end Program.TickMemberTag
