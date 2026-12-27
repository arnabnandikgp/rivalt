import FillMath
import FillEntry
import LeanSVM.Svm.ElfStepBridge

/-! Relate the prices in the allocation to the actual book checks. -/
set_option autoImplicit false
set_option maxRecDepth 8192
set_option maxHeartbeats 2700000
namespace Pilot.FillPolicy
open LeanSVM LeanSVM.Verify Pilot.Fill

def Reads {α : Type} (m : SolanaM α) := ∀ {s t x}, m s = .ok x t → t = s

theorem readsBind {α β : Type} {m : SolanaM α} {k : α → SolanaM β}
    (r : Reads m) (rest : ∀ a, Reads (k a)) : Reads (m >>= k) := by
  intro s t x h
  obtain ⟨a,u,b,c⟩ := (bind_ok_iff ..).mp h
  exact (rest a c).trans (r b)

theorem r8 (p : Ptr) : Reads (rawLoadU8 p) := by intro s t a h; cases h; rfl
theorem r16 (p : Ptr) : Reads (rawLoadU16 p) := by intro s t a h; cases h; rfl
theorem r32 (p : Ptr) : Reads (rawLoadU32 p) := by intro s t a h; cases h; rfl
theorem r64 (p : Ptr) : Reads (rawLoadU64 p) := by intro s t a h; cases h; rfl
theorem req (b : Bool) (e : Ptr) : Reads (SolanaM.require b e) := fun h => ((require_ok_iff ..).mp h).2
theorem keys (a b : Ptr) : Reads (pubkeyEq a b) := fun h => ((pubkeyEq_ok_iff ..).mp h).2
theorem ret {α : Type} (x : α) : Reads (pure x) := by intro s t a h; cases h; rfl

local macro "read_op" : tactic =>
  `(tactic| with_reducible first
    | exact r8 _
    | exact r16 _
    | exact r32 _
    | exact r64 _
    | exact req _ _
    | exact keys _ _
    | exact ret _)

theorem flatRead (p r : Ptr) : Reads (flat p r) := by
  unfold flat check loadU8 loadU32 loadU64
  repeat' first | read_op | with_reducible refine readsBind (by read_op) fun _ => ?_

theorem linkedRead (a b c : Ptr) : Reads (linked a b c) := by
  unfold linked check
  iterate 14 refine readsBind (by read_op) fun _ => ?_
  exact flatRead _ _

theorem bindingRead (a b c d : Ptr) : Reads (binding a b c d) := by
  unfold binding check loadU8 loadU16 loadU32 loadU64
  refine readsBind (linkedRead _ _ _) fun _ => ?_
  repeat' first | read_op | with_reducible refine readsBind (by read_op) fun _ => ?_

theorem sizeRead (a n : Ptr) : Reads (Fill.size a n) :=
  readsBind (readsBind (r8 _) (fun _ => req _ _)) fun _ => readsBind (r64 _) fun _ => req _ _

local macro "skip_read " h:ident : tactic =>
  `(tactic|
    (have rr := (bind_ok_iff ..).mp $h; clear $h; obtain ⟨val, st, rd, $h⟩ := rr
     first
       | rw [loadU64_ok_iff] at rd
       | rw [loadU8_ok_iff] at rd
       | rw [require_ok_iff] at rd
       | (unfold check at rd; rw [require_ok_iff] at rd)
     obtain ⟨_, eq⟩ := rd
     subst st))

theorem askPrice {a b c d p q : Ptr} {s t : SvmState} (h : ask a b c d p s = .ok q t) :
    t = s ∧ Price q := by
  unfold ask at h
  obtain ⟨_,u,bc,r⟩ := (bind_ok_iff ..).mp h
  have eq := bindingRead _ _ _ _ bc
  subst u
  obtain ⟨v,w,load,h⟩ := (bind_ok_iff ..).mp r
  obtain ⟨_,eq⟩ := (loadU64_ok_iff ..).mp load
  subst w
  obtain ⟨_,w,test,h⟩ := (bind_ok_iff ..).mp h
  obtain ⟨ok,eq⟩ := (require_ok_iff ..).mp test
  subst w
  simp only [Bool.and_eq_true, decide_eq_true_eq, ge_iff_le, UInt64.le_iff_toNat_le] at ok
  repeat' first
    | (obtain ⟨rfl,eq⟩ := (pure_ok_iff ..).mp h
       exact ⟨eq, by first | left; exact ok | right; rfl⟩)
    | skip_read h
    | split at h

end Pilot.FillPolicy
