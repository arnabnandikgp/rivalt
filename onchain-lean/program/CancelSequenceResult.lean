import CancelSequence
import OwnerProof
import CollectSequence

namespace Program.CancelSequenceResult
open LeanSVM LeanSVM.Verify Venue OwnerImage OwnerEvents
open CollectSequence (bind refused)
variable {s t : SvmState} {m r code : Ptr} {done : Bool}

/-- The execution increment is provisional until the entire instruction
commits. A failed margin increment exposes it only in the attempted state. -/
def first (s : SvmState) (r : Ptr) :=
  s.writeU64 (r+108) (s.readU64 (r+108)+1)

def written (s : SvmState) (m r : Ptr) :=
  (first s r).writeU64 (m+101) (s.readU64 (m+101)+1)

def fits (s : SvmState) (a off : Ptr) := (s.readU64 (a+off)).toNat+1 < 2^64

def allowed (s : SvmState) (m r : Ptr) (done : Bool) :=
  done = true ∧ fits s r 108 ∧ fits s m 101

theorem complete (ok : CancelSequence.advance m r done s = .ok () t) : done = true := by
  obtain ⟨⟨⟩,_,guard,_⟩ := (bind_ok_iff ..).mp ok
  exact ((require_ok_iff ..).mp guard).1

theorem step (s : SvmState) (a off : Ptr) :
    Owner.bump a off s =
      if (s.readU64 (a+off)).toNat+1 < 2^64 then
        .ok () (s.writeU64 (a+off) (s.readU64 (a+off)+1))
      else .err 6010 s := by
  have same : s.readU64 (a+off) < Custody.largest ↔ (s.readU64 (a+off)).toNat+1 < 2^64 := by
    rw [UInt64.lt_iff_toNat_lt,show Custody.largest.toNat = 18446744073709551615 by rfl];omega
  rw [OwnerProof.bumpStep,Transfer.next]
  by_cases yes : s.readU64 (a+off) < Custody.largest
  · rw [ite_eq_left yes,ite_eq_left (same.mp yes)]
  · rw [ite_eq_right yes,ite_eq_right (mt same.mpr yes)]

variable (apart : m.toNat+109 ≤ r.toNat) (fit : r.toNat+124 ≤ 2^64)
include apart fit

theorem margin : (first s r).readU64 (m+101) = s.readU64 (m+101) := by
  have a : (m+101).toNat = m.toNat+101 := u64_add_ofNat_toNat_noWrap (k:=101) (by omega)
  have b : (r+108).toNat = r.toNat+108 := u64_add_ofNat_toNat_noWrap (k:=108) (by omega)
  rw [first,MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]

theorem run (s : SvmState) (done : Bool) :
    CancelSequence.advance m r done s =
      if done then
        if (s.readU64 (r+108)).toNat+1 < 2^64 then
          if (s.readU64 (m+101)).toNat+1 < 2^64 then .ok () (written s m r)
          else .err 6010 (first s r)
        else .err 6010 s
      else .err 6028 s := by
  cases done
  · rfl
  · rw [CancelSequence.advance,bind (show SolanaM.require true 6028 s = .ok () s by rfl),
      ite_eq_left (show true = true from rfl)]
    split
    · next yes =>
      rw [bind (show Owner.bump r 108 s = .ok () (first s r) by rw [step,ite_eq_left yes];rfl),
        step,margin apart fit]
      rfl
    · next no =>
      rw [refused (show Owner.bump r 108 s = .err 6010 s by rw [step,ite_eq_right no])]

theorem result :
    CancelSequence.advance m r done s = .ok () t ↔ allowed s m r done ∧ t = written s m r := by
  rw [run apart fit,allowed,fits,fits]
  grind

theorem admitted :
    (∃ t, CancelSequence.advance m r done s = .ok () t) ↔ allowed s m r done := by
  simp [result apart fit]

theorem refusal :
    CancelSequence.advance m r done s = .err code t ↔
      (done = false ∧ code = 6028 ∧ t = s) ∨
      (done = true ∧ ¬fits s r 108 ∧ code = 6010 ∧ t = s) ∨
      (done = true ∧ fits s r 108 ∧ ¬fits s m 101 ∧ code = 6010 ∧ t = first s r) := by
  rw [run apart fit]
  unfold fits
  grind

end Program.CancelSequenceResult
