import CallGuard
import LeanSVM.LogData

set_option autoImplicit false
namespace Pilot.Before
open LeanSVM LeanSVM.Verify LeanSVM.Compiler LeanSVM.Compiler.CpiSafe
open LeanSVM.Compiler.CpiClear LeanSVM.Compiler.CpiContract LeanSVM.Compiler.LowerStackCell
open LeanSVM.Verify.CpiSafeBound LeanSVM.Verify.CpiSafeParse LeanSVM.Verify.CpiSafeEntry
open LeanSVM.Verify.CpiSafePda LeanSVM.Verify.CpiSafeSpl LeanSVM.Verify.VerifiedCpiHandler
open LeanSVM.Verify.CpiSafeRaw LeanSVM.Verify.CpiSafeSeeds LeanSVM.Compiler.CompileProofs
open Examples.VaultTransfer

/-- Independent of the runtime CPI record and handler, with a bound on the
downward movement of the source stack on success. -/
structure Step {α : Type} (n : Nat) (m : SolanaM α) : Prop where
  quiet : Quiet m
  cost : ∀ {s t : SvmState} {x}, m s = .ok x t → n ≤ s.stackSp.toNat →
    t.stackSp.toNat ≤ s.stackSp.toNat ∧ s.stackSp.toNat ≤ t.stackSp.toNat + n

variable {α β : Type} {n j : Nat} {m : SolanaM α} {k : α → SolanaM β}

theorem stepBind (left : Step j m) (size : j ≤ n) (rest : ∀ a, Step (n-j) (k a)) :
    Step n (m >>= k) := by
  refine ⟨left.quiet.bind (fun a => (rest a).quiet), ?_⟩
  intro s t x run room
  obtain ⟨a, u, first, last⟩ := (bind_ok_iff ..).mp run
  have l := left.cost first (by omega)
  have r := (rest a).cost last (by omega)
  omega

theorem zeroBind (left : Step 0 m) (rest : ∀ a, Step n (k a)) :
    Step n (m >>= k) := stepBind left (Nat.zero_le _) rest

theorem fixed (q : Quiet m) (eq : ∀ {s t : SvmState} {x}, m s = .ok x t → t.stackSp = s.stackSp) :
    Step n m := by
  refine ⟨q, fun run _ => ?_⟩
  rw [eq run]
  omega

theorem ret (x : α) : Step n (pure x : SolanaM α) :=
  fixed (Quiet.pure _) (by intro s t a h; cases h; rfl)

theorem req (b : Bool) (e : UInt64) : Step n (SolanaM.require b e) :=
  fixed (require_quiet _ _) (by intro s t a h; rw [((require_ok_iff ..).mp h).2])

theorem alloc (z : UInt64) : Step ((z + 7) &&& 0xFFFFFFFFFFFFFFF8).toNat (stackAlloc z) := by
  refine ⟨stackAlloc_quiet _, ?_⟩
  intro s t p h room
  obtain ⟨rfl, rfl⟩ := (stackAlloc_ok_iff ..).mp h
  dsimp only
  rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr room)]
  omega

private theorem patchWord (s : SvmState) (g : LeanSVM.Compiler.StackHostFree.Handler)
    (slots : List CpiCallerSlot) (p v : UInt64) :
    ({ s with cpiHandler := g, callerSlots := slots } : SvmState).writeU64 p v =
      { s.writeU64 p v with cpiHandler := g, callerSlots := slots } := by
  have q := storeU64_quiet p 0 v g slots s
  simp only [storeU64, rawStoreU64, UInt64.add_zero, CpiSafeBound.patch] at q
  exact (SvmStep.ok.inj q).2

theorem clock (p : Ptr) : Step n (getClock p) := by
  apply fixed
  · intro g slots s
    unfold getClock sysGetClock
    split
    · rfl
    · split
      · rfl
      · simp only [patchWord]
        rfl
  · intro s t x h
    unfold getClock sysGetClock at h
    split at h
    · cases h; rfl
    · split at h <;> cases h
      rfl

private theorem copyLoop (dst src size : Ptr) (n : Nat) (s : SvmState)
    (g : LeanSVM.Compiler.StackHostFree.Handler) (slots : List CpiCallerSlot) :
    sysMemcpy.loop dst src size n { s with cpiHandler := g, callerSlots := slots } =
      { sysMemcpy.loop dst src size n s with cpiHandler := g, callerSlots := slots } ∧
    (sysMemcpy.loop dst src size n s).stackSp = s.stackSp := by
  induction n generalizing s with
  | zero => simp [sysMemcpy.loop]
  | succ n ih =>
    let off := (size.toNat - (n + 1)).toUInt64
    simp only [sysMemcpy.loop]
    exact ih (s.writeU8 (dst + off) (s.readU8 (src + off)))

theorem copy (dst src size : Ptr) : Step n (memcpy dst src size) := by
  apply fixed
  · intro g slots s
    unfold memcpy
    rw [sysMemcpy_eq_loop, sysMemcpy_eq_loop]
    split
    · rfl
    · rw [(copyLoop dst src size size.toNat s g slots).1]; rfl
  · intro s t x h
    unfold memcpy at h
    rw [sysMemcpy_eq_loop] at h
    split at h
    · cases h
    · cases h
      exact (copyLoop dst src size size.toNat s s.cpiHandler s.callerSlots).2

private theorem fields (s : SvmState) (p : Ptr) (n : Nat)
    (g : LeanSVM.Compiler.StackHostFree.Handler) (slots : List CpiCallerSlot) :
    LogData.fields { s with cpiHandler := g, callerSlots := slots } p n = LogData.fields s p n := by
  induction n generalizing p with
  | zero => rfl
  | succ n ih =>
    simp only [LogData.fields, ih, SvmState.readBytes_eq_memReadBytes]
    rfl

theorem log (p size : Ptr) : Step n (sysLogData p size) := by
  apply fixed
  · intro g slots s
    unfold sysLogData
    rw [fields]
    rfl
  · intro s t x h
    cases h
    rfl

theorem read8 (p : Ptr) : Step n (rawLoadU8 p) :=
  fixed (fun _ _ _ => rfl) (by intro s t x h; cases h; rfl)

theorem write8 (p : Ptr) (v : UInt8) : Step n (rawStoreU8 p v) := by
  have q := storeU8_quiet p 0 v
  simp only [storeU8, UInt64.add_zero] at q
  exact fixed q (by intro s t x h; cases h; rfl)

theorem read16 (p : Ptr) : Step n (rawLoadU16 p) :=
  fixed (fun _ _ _ => rfl) (by intro s t x h; cases h; rfl)

theorem write16 (p : Ptr) (v : UInt16) : Step n (rawStoreU16 p v) := by
  have q := storeU16_quiet p 0 v
  simp only [storeU16, UInt64.add_zero] at q
  exact fixed q (by intro s t x h; cases h; rfl)

theorem read32 (p : Ptr) : Step n (rawLoadU32 p) :=
  fixed (fun _ _ _ => rfl) (by intro s t x h; cases h; rfl)

theorem write32 (p : Ptr) (v : UInt32) : Step n (rawStoreU32 p v) := by
  have q := storeU32_quiet p 0 v
  simp only [storeU32, UInt64.add_zero] at q
  exact fixed q (by intro s t x h; cases h; rfl)

theorem read64 (p : Ptr) : Step n (rawLoadU64 p) :=
  fixed (fun _ _ _ => rfl) (by intro s t x h; cases h; rfl)

theorem write64 (p : Ptr) (v : UInt64) : Step n (rawStoreU64 p v) := by
  have q := storeU64_quiet p 0 v
  simp only [storeU64, UInt64.add_zero] at q
  exact fixed q (by intro s t x h; cases h; rfl)

theorem equals (a b : Ptr) : Step n (pubkeyEq a b) :=
  fixed (pubkeyEq_quiet _ _) (by intro s t x h; rw [((pubkeyEq_ok_iff ..).mp h).2])

theorem next (a : Ptr) : Step n (AccountView.nextCursor a) := by
  refine fixed ?_ (by intro s t x h; rw [((nextCursor_ok_iff ..).mp h).1])
  unfold AccountView.nextCursor
  refine Quiet.bind (fun _ _ _ => rfl) fun d => ?_
  split
  · exact Quiet.bind (loadU64_quiet _) fun _ => Quiet.pure _
  · exact Quiet.pure _

theorem add (a b : Ptr) : Step n (checkedAdd64 a b) :=
  zeroBind (req _ _) (fun _ => ret _)

theorem nondup (a : Ptr) (e : UInt64) : Step n (AccountView.requireNonDup a e) :=
  zeroBind (read8 _) (fun _ => req _ _)

theorem signer (a : Ptr) : Step n (AccountView.isSigner a) :=
  zeroBind (read8 _) (fun _ => ret _)

theorem executable (a : Ptr) : Step n (AccountView.isExecutable a) :=
  zeroBind (read8 _) (fun _ => ret _)

theorem skip (a : Ptr) (count : UInt64) : Step n (Input.skipAccounts a count) := by
  unfold Input.skipAccounts
  split
  · exact ret _
  · exact zeroBind (next _) fun b => skip b (count - 1)
termination_by count.toNat
decreasing_by
  have nz : count ≠ 0 := by assumption
  have pos : count.toNat ≠ 0 := fun h => nz (UInt64.toNat_inj.mp h)
  rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by rw [UInt64.toNat_one]; omega)),
    UInt64.toNat_one]
  omega

macro "simple_action" : tactic =>
  `(tactic| with_reducible first
    | exact ret _
    | exact req _ _
    | exact read8 _
    | exact read16 _
    | exact read32 _
    | exact read64 _
    | exact write8 _ _
    | exact write16 _ _
    | exact write32 _ _
    | exact write64 _ _
    | exact equals _ _
    | exact add _ _
    | exact next _
    | exact nondup _ _
    | exact signer _
    | exact executable _
    | exact clock _
    | exact copy _ _ _
    | exact log _ _
    | exact skip _ _)

theorem parse (p : Ptr) : Step n (Input.parse9 p) := by
  unfold Input.parse9 Input.numAccounts
  repeat' first | simple_action | refine zeroBind ?_ fun _ => ?_

end Pilot.Before
