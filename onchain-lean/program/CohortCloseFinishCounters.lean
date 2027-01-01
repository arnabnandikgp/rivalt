import CohortCloseFinishStep

namespace Program.CohortCloseFinishCounters
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open FlatDefaultChain (init)
open CollectSequence (bind refused)
variable {s t : SvmState} {ma ex : Ptr} {m rec : Bytes}
variable {i j : Nat}
open CohortCloseFinishStep

def inc (data : Bytes) (i : Nat) := update data i (Wire.read data i 8)
def record (rec : Bytes) := update (inc rec 108) 116 (Wire.read rec 116 8)

def commit (ma ex : Ptr) : SolanaM Unit := do
  Owner.bump ma (UInt64.ofNat 101)
  Owner.bump ex (UInt64.ofNat 108)
  Owner.bump ex (UInt64.ofNat 116)

def ready (m rec : Bytes) := Room m 101 ∧ Room rec 108 ∧ Room rec 116

structure Saved (s t : SvmState) (ma ex : Ptr) (m rec : Bytes) : Prop where
  margin : BytesAt t ma (inc m 101)
  execution : BytesAt t ex (record rec)
  frame : ∀ j, ¬inSpanNat ma m.length j → ¬inSpanNat ex rec.length j → t.mem j = s.mem j
  trace : traceOf t = traceOf s
  stack : t.stackSp = s.stackSp

variable (margin : BytesAt s ma m) (execution : BytesAt s ex rec)
  (disjoint : Apart ma m.length ex rec.length) (ml : 109 ≤ m.length) (xl : 124 ≤ rec.length)
include margin execution disjoint ml xl

theorem saved (ok : ready m rec) :
    ∃ t, commit ma ex s = .ok () t ∧ Saved s t ma ex m rec := by
  obtain ⟨_,o1,h1⟩ := checked (init margin) ml (by decide : 0 ≤ 101) ok.1
  have image := retain h1 execution disjoint
  obtain ⟨_,o2,h2⟩ := checked (init image) (by omega) (by decide : 0 ≤ 108) ok.2.1
  obtain ⟨t,o3,h3⟩ := checked h2 xl (by decide : 108+8 ≤ 116) ok.2.2
  refine ⟨t,?_,retain h3 h1.out.data (by rw [inc,h1.len];exact disjoint.swap),h3.out.data,?_,
    h3.out.quiet.trans h1.out.quiet,h3.level.trans h1.level⟩
  · rw [commit,bind o1,bind o2,o3]
  · intro j away other
    exact (h3.out.frame j (by rw [h3.len];exact other)).trans
      (h1.out.frame j (by rw [h1.len];exact away))

theorem failed (bad : ¬ready m rec) :
    ∃ t, commit ma ex s = .err 6010 t ∧ traceOf t = traceOf s ∧ t.stackSp = s.stackSp := by
  by_cases mOK : Room m 101
  · obtain ⟨_,o1,h1⟩ := checked (init margin) ml (by decide) mOK
    have image := retain h1 execution disjoint
    by_cases eOK : Room rec 108
    · obtain ⟨_,o2,h2⟩ := checked (init image) (by omega) (by decide) eOK
      have full : ¬Room rec 116 := fun n => bad ⟨mOK,eOK,n⟩
      have o3 := denied h2 xl (by decide) full
      refine ⟨_,?_,h2.out.quiet.trans h1.out.quiet,h2.level.trans h1.level⟩
      rw [commit,bind o1,bind o2,o3]
    · have o2 := denied (init image) (by omega) (by decide) eOK
      refine ⟨_,?_,h1.out.quiet,h1.level⟩
      rw [commit,bind o1,refused o2]
  · have o1 := denied (init margin) ml (by decide) mOK
    exact ⟨s,by rw [commit,refused o1],rfl,rfl⟩

end Program.CohortCloseFinishCounters
