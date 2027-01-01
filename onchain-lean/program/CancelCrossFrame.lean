import CancelCrossResult

namespace Program.CancelCrossFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CancelCrossInput (Input reserved orders)
open PlacementMarketMove (slot)
open CancelCrossStage (stage staged Staged Unchanged room)
open CancelCrossResult (allowed result after)
variable {s t a : SvmState} {m r held total : Ptr} {ma rec : Raw} {i : Nat} {done : Bool}

def Outside (m r : Ptr) (i : Nat) (z : Ptr) :=
  Unchanged m i z ∧ (z.toNat < r.toNat+108 ∨ r.toNat+116 ≤ z.toNat) ∧
    (z.toNat < m.toNat+101 ∨ m.toNat+109 ≤ z.toNat)

structure Effect (s t : SvmState) (m r : Ptr) (i : Nat) (ma rec : Raw) (held total : Ptr) : Prop where
  released : (t.readU64 (slot m i+84)).toNat + held.toNat = reserved ma i
  count : (t.readU32 (slot m i+92)).toNat + 1 = orders ma i
  generation : t.readU64 (slot m i+76) = s.readU64 (slot m i+76)
  aggregate : t.readU64 (m+91) = total
  margin : (t.readU64 (m+101)).toNat = Wire.read ma.data 101 8+1
  execution : (t.readU64 (r+108)).toNat = Wire.read rec.data 108 8+1
  nonce : t.readU64 (r+116) = s.readU64 (r+116)
  trace : traceOf t = traceOf s
  level : t.stackSp = s.stackSp
  keep : ∀ z, Outside m r i z → t.mem z = s.mem z

variable (h : Input s m r i ma rec)
include h

theorem finished (out : Staged s a m r i ma rec held total)
    (seq : CancelSequenceFrame.Effect a t m r) :
    Effect s t m r i ma rec held total := by
  have hi := room h
  have fit := h.fit
  have pos := h.pos
  have sep := h.apart
  have x : (m+91).toNat = m.toNat+91 := u64_add_ofNat_toNat_noWrap (k:=91) (by omega)
  have b : (slot m i+84).toNat = (slot m i).toNat+84 :=
    u64_add_ofNat_toNat_noWrap (k:=84) (by omega)
  have c : (slot m i+92).toNat = (slot m i).toNat+92 :=
    u64_add_ofNat_toNat_noWrap (k:=92) (by omega)
  have d : (slot m i+76).toNat = (slot m i).toNat+76 :=
    u64_add_ofNat_toNat_noWrap (k:=76) (by omega)
  have keep (z : Ptr) (off : Outside m r i z) : t.mem z = s.mem z :=
    (seq.keep z off.2.1 off.2.2).trans (out.keep z off.1)
  refine ⟨?_,?_,?_,?_,?_,?_,seq.nonce.trans out.nonce,seq.trace.trans out.trace,
    seq.level.trans out.level,keep⟩
  · have eq : t.readU64 (slot m i+84) = a.readU64 (slot m i+84) :=
      MemBytes.readU64_of_mem_eq (by omega) (fun z ge lt => seq.keep z (by omega) (by omega))
    rw [eq,out.released]
  · have eq : t.readU32 (slot m i+92) = a.readU32 (slot m i+92) :=
      MemBytes.readU32_of_mem_eq (by omega) (fun z ge lt => seq.keep z (by omega) (by omega))
    rw [eq,out.count]
  · exact MemBytes.readU64_of_mem_eq (by omega)
      (fun z ge lt => keep z (by unfold Outside Unchanged;omega))
  · have eq : t.readU64 (m+91) = a.readU64 (m+91) :=
      MemBytes.readU64_of_mem_eq (by omega) (fun z ge lt => seq.keep z (by omega) (by omega))
    rw [eq,out.aggregate]
  · rw [seq.margin,out.parent]
  · rw [seq.execution,out.execution]

theorem stored (ok : CancelCross.commit m r (slot m i) held total done s = .ok () t) :
    Effect s t m r i ma rec held total := by
  have yes := ((result h).mp ok).1.1
  rw [after h yes] at ok
  exact finished h (staged h yes total)
    (CancelSequenceFrame.stored (by have := h.apart;omega) h.fit ok)

/-- The caller checks the aggregate release independently. Only with
that equation does a successful suffix preserve the other reservations. -/
theorem retained (release : total.toNat + held.toNat = (word ma 91).toNat)
    (ok : CancelCross.commit m r (slot m i) held total done s = .ok () t) :
    (t.readU64 (m+91)).toNat + held.toNat = (s.readU64 (m+91)).toNat ∧
    (t.readU64 (m+91)).toNat - (t.readU64 (slot m i+84)).toNat =
      (s.readU64 (m+91)).toNat - (s.readU64 (slot m i+84)).toNat ∧
    (t.readU64 (m+91)).toNat + (s.readU64 (slot m i+84)).toNat =
      (s.readU64 (m+91)).toNat + (t.readU64 (slot m i+84)).toNat := by
  have out := stored h ok
  have same := out.released
  rw [out.aggregate,h.aggregate,h.funds]
  omega

end Program.CancelCrossFrame
