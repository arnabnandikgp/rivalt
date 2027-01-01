import CancelCrossInput

namespace Program.CancelCrossStage
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CancelCrossInput (Input raw reserved orders)
open PlacementMarketMove (slot)
variable {s t : SvmState} {m r held total : Ptr} {ma rec : Raw} {i : Nat} {done : Bool}

def stage (s : SvmState) (m : Ptr) (i : Nat) (held total : Ptr) :=
  (CancelSlotResult.written s (slot m i) held).writeU64 (m+91) total

def Unchanged (m : Ptr) (i : Nat) (z : Ptr) :=
  (z.toNat < (slot m i).toNat+84 ∨ (slot m i).toNat+96 ≤ z.toNat) ∧
    (z.toNat < m.toNat+91 ∨ m.toNat+99 ≤ z.toNat)

structure Staged (s t : SvmState) (m r : Ptr) (i : Nat) (ma rec : Raw) (held total : Ptr) : Prop where
  released : (t.readU64 (slot m i+84)).toNat + held.toNat = reserved ma i
  count : (t.readU32 (slot m i+92)).toNat + 1 = orders ma i
  aggregate : t.readU64 (m+91) = total
  parent : (t.readU64 (m+101)).toNat = Wire.read ma.data 101 8
  execution : (t.readU64 (r+108)).toNat = Wire.read rec.data 108 8
  nonce : t.readU64 (r+116) = s.readU64 (r+116)
  trace : traceOf t = traceOf s
  level : t.stackSp = s.stackSp
  keep : ∀ z, Unchanged m i z → t.mem z = s.mem z

variable (h : Input s m r i ma rec)
include h

theorem room : (slot m i).toNat+96 ≤ r.toNat := by
  have := h.apart
  have := h.active
  have := h.cap
  rw [h.pos]
  omega

theorem staged (yes : held.toNat ≤ reserved ma i ∧ 0 < orders ma i) (total : Ptr) :
    Staged s (stage s m i held total) m r i ma rec held total := by
  have op : CancelSlot.change (slot m i) held s = .ok () (CancelSlotResult.written s (slot m i) held) :=
    (CancelSlotWire.result h.selected h.len).mpr ⟨yes,rfl⟩
  have hi := room h
  have fit := h.fit
  have pos := h.pos
  have sep := h.apart
  have out := CancelSlotResult.stored (by omega) op
  have a : (m+91).toNat = m.toNat+91 := u64_add_ofNat_toNat_noWrap (k:=91) (by omega)
  have b : (slot m i+84).toNat = (slot m i).toNat+84 :=
    u64_add_ofNat_toNat_noWrap (k:=84) (by omega)
  have c : (slot m i+92).toNat = (slot m i).toNat+92 :=
    u64_add_ofNat_toNat_noWrap (k:=92) (by omega)
  have d : (m+101).toNat = m.toNat+101 := u64_add_ofNat_toNat_noWrap (k:=101) (by omega)
  have e : (r+108).toNat = r.toNat+108 := u64_add_ofNat_toNat_noWrap (k:=108) (by omega)
  have f : (r+116).toNat = r.toNat+116 := u64_add_ofNat_toNat_noWrap (k:=116) (by omega)
  have keep (z : Ptr) (off : Unchanged m i z) : (stage s m i held total).mem z = s.mem z := by
    rw [stage,MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by have := off.2;omega)]
    exact out.keep z off.1
  have stable (q : Ptr) (ge : m.toNat+99 ≤ q.toNat) (le : q.toNat+8 ≤ 2^64)
      (off : q.toNat+8 ≤ (slot m i).toNat+84 ∨ (slot m i).toNat+96 ≤ q.toNat) :
      (stage s m i held total).readU64 q = s.readU64 q :=
    MemBytes.readU64_of_mem_eq le (fun z az bz => keep z (by unfold Unchanged;omega))
  refine ⟨?_,?_,?_,?_,?_,?_,rfl,rfl,keep⟩
  · rw [stage,MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),
      out.released,h.funds]
  · rw [stage,MemBytes.readU32_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),
      out.count,h.number]
  · rw [stage, MemBytes.readU64_writeU64_self]
  · rw [stable (m+101) (by omega) (by omega) (by omega),h.parent]
  · rw [stable (r+108) (by omega) (by omega) (by omega),h.execution]
  · exact stable (r+116) (by omega) (by omega) (by omega)

end Program.CancelCrossStage
