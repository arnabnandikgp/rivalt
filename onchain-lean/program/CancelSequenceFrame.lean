import CancelSequenceResult
import OwnerReceipt

namespace Program.CancelSequenceFrame
open LeanSVM LeanSVM.Verify Venue OwnerImage OwnerEvents
open CancelSequenceResult (first written fits allowed result refusal)
variable {s t : SvmState} {m r code : Ptr} {done : Bool}

structure Frame (s t : SvmState) (m r : Ptr) : Prop where
  nonce : t.readU64 (r+116) = s.readU64 (r+116)
  trace : traceOf t = traceOf s
  level : t.stackSp = s.stackSp
  keep : ∀ z : Ptr, (z.toNat < r.toNat+108 ∨ r.toNat+116 ≤ z.toNat) →
    (z.toNat < m.toNat+101 ∨ m.toNat+109 ≤ z.toNat) → t.mem z = s.mem z

structure Effect (s t : SvmState) (m r : Ptr) : Prop extends Frame s t m r where
  execution : (t.readU64 (r+108)).toNat = (s.readU64 (r+108)).toNat+1
  margin : (t.readU64 (m+101)).toNat = (s.readU64 (m+101)).toNat+1

variable (apart : m.toNat+109 ≤ r.toNat) (fit : r.toNat+124 ≤ 2^64)
include apart fit

theorem frames (s : SvmState) :
    Frame s (first s r) m r ∧ Frame s (written s m r) m r := by
  have a : (m+101).toNat = m.toNat+101 := u64_add_ofNat_toNat_noWrap (k:=101) (by omega)
  have b : (r+108).toNat = r.toNat+108 := u64_add_ofNat_toNat_noWrap (k:=108) (by omega)
  have c : (r+116).toNat = r.toNat+116 := u64_add_ofNat_toNat_noWrap (k:=116) (by omega)
  have unchanged (z : Ptr) (off : z.toNat < r.toNat+108 ∨ r.toNat+116 ≤ z.toNat) :
      (first s r).mem z = s.mem z :=
    MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  have nonce : (first s r).readU64 (r+116) = s.readU64 (r+116) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun z ge _ => unchanged z (by omega))
  refine ⟨⟨nonce,rfl,rfl,fun z off _ => unchanged z off⟩,?_,rfl,rfl,?_⟩
  · rw [written,MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),nonce]
  · intro z exec margin
    rw [written,MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),unchanged z exec]

theorem stored (ok : CancelSequence.advance m r done s = .ok () t) :
    Effect s t m r := by
  obtain ⟨⟨_,exec,margin⟩,rfl⟩ := (result apart fit).mp ok
  have a : (m+101).toNat = m.toNat+101 := u64_add_ofNat_toNat_noWrap (k:=101) (by omega)
  have b : (r+108).toNat = r.toNat+108 := u64_add_ofNat_toNat_noWrap (k:=108) (by omega)
  refine ⟨(frames apart fit s).2,?_,?_⟩
  · rw [written,MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),
      first,MemBytes.readU64_writeU64_self]
    exact u64_add_toNat_noWrap exec
  · rw [written,MemBytes.readU64_writeU64_self]
    exact u64_add_toNat_noWrap margin

/-- Prior slot, tick or aggregate writes may already be present in s.
Rollback restores the caller's original state even if the execution
increment has occurred before a margin-counter refusal. -/
theorem rollback (err : CancelSequence.advance m r done s = .err code t) (original : SvmState) :
    ¬ allowed s m r done ∧ OwnerReceipt.visible original (CancelSequence.advance m r done s) =
      original ∧ Frame s t m r ∧ t.readU64 (m+101) = s.readU64 (m+101) ∧
      (t.readU64 (r+108)).toNat = (s.readU64 (r+108)).toNat +
        (if done ∧ (s.readU64 (r+108)).toNat+1 < 2^64 then 1 else 0) := by
  have no : ¬ allowed s m r done := by
    intro yes
    obtain ⟨v,ok⟩ := (CancelSequenceResult.admitted apart fit).mpr yes
    rw [err] at ok
    contradiction
  have idle : Frame s s m r := ⟨rfl,rfl,rfl,fun _ _ _ => rfl⟩
  refine ⟨no,by rw [err];rfl,?_⟩
  rcases (refusal apart fit).mp err with ⟨rfl,_,rfl⟩ | ⟨rfl,noRoom,_,rfl⟩ | ⟨rfl,space,_,_,rfl⟩
  · exact ⟨idle,rfl,rfl⟩
  · exact ⟨idle,rfl,by rw [ite_eq_right (fun h => noRoom h.2),Nat.add_zero]⟩
  · refine ⟨(frames apart fit s).1,CancelSequenceResult.margin apart fit,?_⟩
    rw [ite_eq_left ⟨rfl,space⟩,first,MemBytes.readU64_writeU64_self]
    exact u64_add_toNat_noWrap space

end Program.CancelSequenceFrame
