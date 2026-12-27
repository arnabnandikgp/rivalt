import Pilot.Quotes
import LeanSVM.Verify.CpiSafeFrame
import LeanSVM.Verify.CpiSafeAttr
import LeanSVM.Verify.ReplyCheck

/-! Scratch space and serialized inputs for the two-maker quote pilot. -/
set_option autoImplicit false
namespace Pilot.QuoteGuard
open LeanSVM LeanSVM.Verify LeanSVM.Compiler LeanSVM.Compiler.CpiSafe
open LeanSVM.Compiler.CpiClear LeanSVM.Compiler.CpiContract LeanSVM.Compiler.LowerStackCell
open LeanSVM.Verify.CpiSafeBound LeanSVM.Verify.CpiSafeParse LeanSVM.Verify.CpiSafeEntry
open LeanSVM.Verify.CpiSafePda LeanSVM.Verify.CpiSafeFrame LeanSVM.Verify.CpiSafeRaw
open LeanSVM.Verify.CpiSafeSeeds LeanSVM.Verify.CpiInvokeAuto LeanSVM.Compiler.CompileProofs

private theorem next_quiet (a : AccountView) : Quiet (AccountView.nextCursor a) := by
  unfold AccountView.nextCursor
  refine Quiet.bind (fun _ _ _ => rfl) fun d => ?_
  split
  · exact Quiet.bind (loadU64_quiet _) fun _ => Quiet.pure _
  · exact Quiet.pure _

private theorem skip_quiet (a : AccountView) (n : UInt64) : Quiet (Input.skipAccounts a n) := by
  rw [Input.skipAccounts]
  split
  · exact Quiet.pure _
  · exact Quiet.bind (next_quiet _) fun b => skip_quiet b (n - 1)
termination_by n.toNat
decreasing_by
  have nz : n ≠ 0 := by assumption
  have pos : n.toNat ≠ 0 := fun h => nz (UInt64.toNat_inj.mp h)
  rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by rw [UInt64.toNat_one]; omega)),
    UInt64.toNat_one]
  omega

theorem parse_quiet (p : Ptr) : Quiet (Input.parseStrict6 p) := by
  have parse : Quiet (Input.parse6 p) := by
    unfold Input.parse6
    exact Quiet.bind (loadU64_quiet _) fun _ => Quiet.bind (require_quiet _ _) fun _ =>
      Quiet.bind (next_quiet _) fun _ => Quiet.bind (next_quiet _) fun _ =>
      Quiet.bind (next_quiet _) fun _ => Quiet.bind (next_quiet _) fun _ =>
      Quiet.bind (next_quiet _) fun _ => Quiet.bind (next_quiet _) fun _ => Quiet.bind (skip_quiet _ _) fun _ =>
      Quiet.bind (loadU64_quiet _) fun _ => Quiet.pure _
  have nd (a : Ptr) : Quiet (AccountView.requireNonDup a) :=
    Quiet.bind (fun _ _ _ => rfl) fun _ => require_quiet _ _
  unfold Input.parseStrict6
  refine Quiet.bind parse fun ⟨_, _, _, _, _, _, _, _⟩ => ?_
  exact Quiet.bind (nd _) fun _ => Quiet.bind (nd _) fun _ => Quiet.bind (nd _) fun _ =>
    Quiet.bind (nd _) fun _ => Quiet.bind (nd _) fun _ => Quiet.bind (nd _) fun _ => Quiet.pure _

/-- A step that uses no handler or slot information and changes no account input. -/
def LocalStep {α : Type} (act : SolanaM α) := Quiet act ∧ Scratch act

theorem LocalStep.bind {α β : Type} {act : SolanaM α} {next : α → SolanaM β}
    (one : LocalStep act) (two : ∀ x, LocalStep (next x)) : LocalStep (act >>= next) :=
  ⟨one.1.bind fun x => (two x).1, one.2.bind fun x => (two x).2⟩

theorem local_step [GuardCode] {α : Type} {s : SvmState} {accs : List AccountView}
    {act : SolanaM α} {next : α → SolanaM Unit} (holds : Holds accs s) (one : LocalStep act)
    (rest : ∀ x t, Holds accs t → t.stackSp = s.stackSp → Same (Seen cpiPriv) (next x) t) :
    Same (Seen cpiPriv) (act >>= next) s := by
  refine quiet_bind one.1 fun x t run _ => ?_
  have stays := one.2 _ _ _ run
  exact rest x t (holds.of_same stays.input stays.slots (stays.stack ▸ holds.stack)) stays.stack

theorem load64 (a : Ptr) : LocalStep (rawLoadU64 a) := ⟨loadU64_quiet _, scratch_load _⟩

theorem need (b : Bool) (code : UInt64) : LocalStep (SolanaM.require b code) := by
  refine ⟨require_quiet _ _, fun s _ _ run => ?_⟩
  cases b <;> cases run
  exact .refl s

theorem key (a b : Ptr) : LocalStep (pubkeyEq a b) := by
  refine ⟨pubkeyEq_quiet _ _, fun s _ _ run => ?_⟩
  obtain rfl := (ReplyCheck.producer run).1
  exact .refl _

theorem pure_step {α : Type} (a : α) : LocalStep (pure a) :=
  ⟨Quiet.pure _, fun s _ _ run => by cases run; exact .refl s⟩

theorem store (a o v : Ptr) (low : (a + o).toNat + 8 ≤ ACC_MEM_LO.toNat) : LocalStep (storeU64 a o v) :=
  ⟨storeU64_quiet _ _ _, scratch_store64 low⟩

theorem write_stays (s : SvmState) (p : Ptr) (l : List UInt8) (low : p.toNat + l.length ≤ ACC_MEM_LO.toNat) :
    Stays s (s.writeBytes p l) := by
  have slots : ∀ (bs : List UInt8) (u : SvmState) (q : Ptr),
      (u.writeBytes q bs).stackSp = u.stackSp ∧ (u.writeBytes q bs).callerSlots = u.callerSlots := by
    intro bs
    induction bs with
    | nil => exact fun _ _ => ⟨rfl, rfl⟩
    | cons b bs ih => exact fun u q => ih (u.writeU8 q b) (q + 1)
  have := ACC_MEM_LO.toNat_lt
  exact ⟨(slots l s p).1, (slots l s p).2, fun x hx =>
    SvmState.writeBytes_mem_outside _ _ _ _ (by omega) (.inr (by omega))⟩

theorem reply (a n b : Ptr) (out : a.toNat + n.toNat ≤ ACC_MEM_LO.toNat)
    (pid : b.toNat + 32 ≤ ACC_MEM_LO.toNat) : LocalStep (sysGetReturnData a n b) := by
  constructor
  · intro g slots s
    unfold sysGetReturnData
    dsimp only
    split
    · rfl
    split
    · rfl
    rw [writeBytes_patch g slots _ s a, writeBytes_patch g slots _ _ b]
    rfl
  · intro s v t run
    unfold sysGetReturnData at run
    dsimp only at run
    split at run
    · cases run; exact .refl s
    split at run
    · cases run
    cases run
    refine (write_stays s _ _ ?_).trans (write_stays _ _ _ ?_)
    · rw [List.length_take]; omega
    · simpa [pad32_length] using pid

theorem compare (a b n c : Ptr) (low : c.toNat + 4 ≤ ACC_MEM_LO.toNat) :
    LocalStep (sysMemcmp a b n c) := by
  constructor
  · intro g slots s
    have same : ∀ (k : Nat) (off : Ptr),
        ({s with cpiHandler := g, callerSlots := slots} : SvmState).memcmpLoop a b k off =
        s.memcmpLoop a b k off := by
      intro k
      induction k with
      | zero => exact fun _ => rfl
      | succ k ih =>
        intro off
        simp only [SvmState.memcmpLoop, ih]
        rfl
    unfold sysMemcmp
    split
    · rfl
    rw [same]
    rfl
  · intro s v t run
    unfold sysMemcmp at run
    split at run
    · cases run
    cases run
    have := ACC_MEM_LO.toNat_lt
    exact ⟨rfl, rfl, fun x hx => MemBytes.writeU32_mem_outside _ _ _ _ (by omega) (.inr (by omega))⟩

theorem result_quiet (a n : Ptr) : Quiet (sysSetReturnData a n) := by
  intro g slots s
  unfold sysSetReturnData
  split
  · rfl
  simp only [SvmState.readBytes_eq_memReadBytes]
  rfl

end Pilot.QuoteGuard
