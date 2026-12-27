import QuotePlan
import QuoteCall

/-! Derive the two calls from the six actual input slots and both request
ranges. Handles refusals and successful continuations in execution order. -/
set_option autoImplicit false
namespace Pilot.QuoteGuard
open LeanSVM LeanSVM.Verify LeanSVM.Compiler LeanSVM.Compiler.CpiSafe
open LeanSVM.Compiler.CpiClear LeanSVM.Compiler.CpiContract LeanSVM.Compiler.LowerStackCell
open LeanSVM.Verify.CpiSafeBound LeanSVM.Verify.CpiSafeParse LeanSVM.Verify.CpiSafeEntry
open LeanSVM.Verify.CpiSafePda LeanSVM.Verify.CpiSafeFrame LeanSVM.Verify.CpiSafeRaw
open LeanSVM.Verify.CpiSafeSeeds LeanSVM.Verify.CpiInvokeAuto LeanSVM.Compiler.CompileProofs

def programs (a b : AccountView) : SolanaM Unit := do
  let ka := AccountView.keyPtr a
  let kb := AccountView.keyPtr b
  -- Pin both program identities in the order of the test.
  SolanaM.require ((← loadU64 ka 0) == 0x0ca896419b1190f3 && (← loadU64 ka 8) == 0x107f87bf6b88b1bf &&
    (← loadU64 ka 16) == 0x3107511c1894a784 && (← loadU64 ka 24) == 0xf96761022de3f3b3) Err.incorrectProgramId
  SolanaM.require ((← loadU64 kb 0) == 0xf529812e61496cf9 && (← loadU64 kb 8) == 0xcd28f5f77dd8275d &&
    (← loadU64 kb 16) == 0x2b10f1c9be5a65f3 && (← loadU64 kb 24) == 0x35b8cd5503320b5b) Err.incorrectProgramId

def terms (ix : LeanSVM.ByteSlice) (selected : Ptr) : SolanaM Unit := do
  -- Only the selected one-lot buy from each of maker 1 and maker 2 is in scope.
  SolanaM.require ((← loadU64 ix.ptr 8) == 1 && (← loadU64 selected 0) == 1 &&
    (← loadU64 selected 8) == 1) Err.invalidArgument
  let first := ix.ptr + 104
  let second := first + 174
  SolanaM.require ((← loadU32 first 105) == 1 && (← loadU32 second 105) == 2 &&
    (← loadU8 first 117) == 0 && (← loadU8 second 117) == 0 &&
    (← loadU64 first 118) == 1 && (← loadU64 second 118) == 1) Err.invalidArgument
  SolanaM.require (← pubkeyEq (first + 9) (second + 9)) Err.invalidArgument
  SolanaM.require (← pubkeyEq (first + 41) (second + 41)) Err.invalidArgument

def finish (ix : LeanSVM.ByteSlice) (selected left right : Ptr) : SolanaM Unit := do
  SolanaM.require (left == (← loadU64 ix.ptr 40) && right == (← loadU64 ix.ptr 48)) Err.invalidAccountData
  let fee ← loadU64 selected 32
  let ceiling ← loadU64 ix.ptr 80
  let limit ← loadU64 ix.ptr 72
  SolanaM.require (accepts left right fee ceiling limit) Err.invalidArgument
  let total ← stackAlloc 8
  storeU64 total 0 (left + right + fee)
  sysSetReturnData total 8

theorem programs_local (a b : Ptr) : LocalStep (programs a b) := by
  unfold programs
  repeat' first
    | exact need _ _
    | exact load64 _
    | refine LocalStep.bind ?_ (fun _ => ?_)

theorem terms_local (ix : LeanSVM.ByteSlice) (out : Ptr) : LocalStep (terms ix out) := by
  have a (p o : Ptr) : LocalStep (loadU32 p o) :=
    ⟨fun _ _ _ => rfl, fun s _ _ run => by cases run; exact .refl _⟩
  have b (p o : Ptr) : LocalStep (loadU8 p o) :=
    ⟨fun _ _ _ => rfl, fun s _ _ run => by cases run; exact .refl _⟩
  unfold terms
  repeat' first
    | exact key _ _
    | exact need _ _
    | exact load64 _
    | exact a _ _
    | exact b _ _
    | refine LocalStep.bind ?_ (fun _ => ?_)

private theorem finish_quiet (ix : LeanSVM.ByteSlice) (out x y : Ptr) : Quiet (finish ix out x y) := by
  unfold finish
  repeat' first
    | exact result_quiet _ _
    | exact require_quiet _ _
    | exact loadU64_quiet _
    | exact stackAlloc_quiet _
    | exact storeU64_quiet _ _ _
    | refine Quiet.bind ?_ (fun _ => ?_)

def body (b₁ p₁ a b₂ p₂ b : Ptr) (ix : LeanSVM.ByteSlice) : SolanaM Unit := do
  programs a b
  let selected ← stackAlloc 88
  Select.plan ix.ptr selected
  terms ix selected
  let first := ix.ptr + 104
  let second := first + 174
  let left ← Quotes.confirm b₁ p₁ a first
  let right ← Quotes.confirm b₂ p₂ b second
  finish ix selected left right

def parsed (execute : Ptr → Ptr → Ptr → Ptr → Ptr → Ptr → LeanSVM.ByteSlice → SolanaM Unit)
    (input : Ptr) : SolanaM Unit := do
  SolanaM.require ((← Input.numAccounts input) == 6) Err.invalidArgument
  let (b₁, p₁, a, b₂, p₂, b, ix, _) ← Input.parseStrict6 input
  SolanaM.require (ix.len == 452) Err.invalidInstructionData
  execute b₁ p₁ a b₂ p₂ b ix

theorem entry_eq : Quotes.entry = parsed body := by
  funext input
  unfold Quotes.entry parsed body programs terms finish
  simp only [bind_assoc]

private theorem requests {a : Ptr} (lo : ACC_MEM_LO.toNat ≤ a.toNat)
    (hi : a.toNat + 452 < 2 ^ 64) :
    ACC_MEM_LO.toNat ≤ (a + 104).toNat ∧ (a + 104).toNat + 142 ≤ 2 ^ 64 ∧
    ACC_MEM_LO.toNat ≤ (a + 104 + 174).toNat ∧ (a + 104 + 174).toNat + 142 ≤ 2 ^ 64 := by
  have x : (a + 104).toNat = a.toNat + 104 := u64_add_ofNat_toNat_noWrap (k := 104) (by omega)
  have y : (a + 104 + 174).toNat = (a + 104).toNat + 174 :=
    u64_add_ofNat_toNat_noWrap (k := 174) (by omega)
  omega

set_option maxHeartbeats 1200000 in
theorem body_same [GuardCode] {s : SvmState} {ix : LeanSVM.ByteSlice}
    {p : Query.Cursor (Fin 6)} (standing : Standing stackCell p s)
    (low : ACC_MEM_LO.toNat ≤ ix.ptr.toNat) (high : ix.ptr.toNat + 452 < 2 ^ 64) :
    Same (Seen cpiPriv) (body (p.slot 0) (p.slot 1) (p.slot 2) (p.slot 3) (p.slot 4) (p.slot 5) ix) s := by
  unfold body
  refine local_step (standing.holds (Nat.le_refl _)) (programs_local _ _) fun _ v old stack => ?_
  refine quiet_bind (stackAlloc_quiet _) fun out t alloc _ => ?_
  obtain ⟨hp, rfl⟩ := (stackAlloc_ok_iff ..).mp alloc
  have ptr : out = stackCell - 88 := by rw [hp, stack, standing.stack]; rfl
  have current : Holds ((List.finRange 6).map p.slot) {v with stackSp := out} :=
    old.of_same (fun _ _ => rfl) rfl (show out.toNat ≤ stackCell.toNat by rw [ptr]; decide)
  refine local_step current (plan _ out (by rw [ptr]; decide)) fun _ u h1 sp1 => ?_
  refine local_step h1 (terms_local _ _) fun _ w h2 sp2 => ?_
  have sp : w.stackSp = out := sp2.trans sp1
  obtain ⟨lo₁, hi₁, lo₂, hi₂⟩ := requests low high
  have r1 : AllocBound.frameTop callDepthCpi + 392 ≤ w.stackSp.toNat := by rw [sp, ptr]; decide
  refine confirm (leg := ix.ptr + 104) h2 (mem_slots p 0) (mem_slots p 1) (mem_slots p 2) lo₁ hi₁ r1
    fun left t h3 sp3 => ?_
  have r2 : AllocBound.frameTop callDepthCpi + 392 ≤ t.stackSp.toNat := by rw [sp3, sp, ptr]; decide
  refine confirm (leg := ix.ptr + 104 + 174) h3 (mem_slots p 3) (mem_slots p 4) (mem_slots p 5) lo₂ hi₂ r2
    fun right z _ _ => ?_
  exact same_blind (quiet_blind (finish_quiet _ _ _ _)) z

theorem payload {s : SvmState} {specs : List SerializedAccSpec} {len : UInt64}
    (valid : ValidSerializedInput s ACC_MEM_LO specs len) (size : len = 452) :
    ACC_MEM_LO.toNat ≤ (ixPtrOf specs).toNat ∧ (ixPtrOf specs).toNat + 452 < 2 ^ 64 := by
  subst len
  have nw := valid.noWrap
  change ACC_MEM_LO.toNat + 8 + totalAccsBytes specs + 8 + 452 + 32 < 2 ^ 64 at nw
  have total : (afterAccsPtr ACC_MEM_LO specs).toNat = ACC_MEM_LO.toNat + 8 + totalAccsBytes specs :=
    valid.accPtr_toNat (Nat.le_refl _)
  unfold ixPtrOf
  have endPtr : (afterAccsPtr ACC_MEM_LO specs + 8).toNat = (afterAccsPtr ACC_MEM_LO specs).toNat + 8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  omega

set_option maxRecDepth 4096 in
set_option maxHeartbeats 650000 in
private theorem parse_same
    (execute : Ptr → Ptr → Ptr → Ptr → Ptr → Ptr → LeanSVM.ByteSlice → SolanaM Unit)
    (step : ∀ [GuardCode] {s : SvmState} {ix : LeanSVM.ByteSlice} {p : Query.Cursor (Fin 6)},
      Standing stackCell p s → ACC_MEM_LO.toNat ≤ ix.ptr.toNat → ix.ptr.toNat + 452 < 2 ^ 64 →
      Same (Seen cpiPriv) (execute (p.slot 0) (p.slot 1) (p.slot 2) (p.slot 3) (p.slot 4) (p.slot 5) ix) s) :
    RunsSameGuarded (fun _ => Seen cpiPriv) (parsed execute) := by
  intro x s contract _ _
  obtain ⟨specs, len, valid, slots⟩ := contract.callerSlotsValid
  rw [contract.ptrEq] at valid slots
  have sp : s.stackSp = stackCell :=
    (congrArg (fun h => h.stackSp) contract.inputRep.2.symm).trans
      (stackStart_of contract.inputRep.2 contract.modelStackStart)
  change Same (Seen cpiPriv) (parsed execute ACC_MEM_LO) s
  unfold parsed
  refine quiet_bind (loadU64_quiet _) fun _ t read _ => ?_
  obtain ⟨_, initial⟩ := (rawLoadU64_ok_iff ..).mp read
  subst t
  refine quiet_bind (require_quiet _ _) fun _ t ok _ => ?_
  obtain ⟨_, state₀⟩ := (require_ok_iff ..).mp ok
  subst t
  refine quiet_bind (parse_quiet _) fun ⟨b₁, p₁, a, b₂, p₂, b, ix, pid⟩ t run _ => ?_
  obtain ⟨unchanged, enough, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, n0, n1, n2, n3, n4, n5⟩ :=
    valid.parseStrict6_ok run
  subst t
  refine quiet_bind (require_quiet _ _) fun _ t ok _ => ?_
  obtain ⟨length, state₁⟩ := (require_ok_iff ..).mp ok
  subst t
  have fresh (i : Fin 6) : dupAt specs i.val = false := by
    have hi : i.val < specs.length := by omega
    simp only [dupAt, List.getElem?_eq_getElem hi, Option.map_some, Option.getD_some]
    match i with
    | ⟨0, _⟩ => exact n0
    | ⟨1, _⟩ => exact n1
    | ⟨2, _⟩ => exact n2
    | ⟨3, _⟩ => exact n3
    | ⟨4, _⟩ => exact n4
    | ⟨5, _⟩ => exact n5
  let p := parsedCursor specs len 6
  have records : s.callerSlots = callerSlotsOfSpecs ACC_MEM_LO specs :=
    (congrArg (fun h => h.callerSlots) contract.inputRep.2.symm).trans slots
  have standing : Standing stackCell p s := by
    refine ⟨⟨fun cs inside => ?_, fun a inside => ?_, fun a ha b hb => ?_⟩, sp⟩
    · rw [records] at inside
      exact slot_of_valid valid cs inside
    · obtain ⟨i, -, rfl⟩ := List.mem_map.1 inside
      exact (parsed_account valid (k := i.val) (by omega) (fresh i) records).1
    · obtain ⟨i, -, rfl⟩ := List.mem_map.1 ha
      obtain ⟨j, -, rfl⟩ := List.mem_map.1 hb
      exact parsed_apart valid (i := i.val) (j := j.val) (by omega) (by omega) (fresh i) (fresh j) records
  have lenEq : len = 452 := beq_iff_eq.mp length
  obtain ⟨lo, hi⟩ := payload valid lenEq
  exact step (ix := ⟨ixPtrOf specs, len⟩) standing lo hi

@[calls_clear_lemma]
theorem entry_runsSame : RunsSameGuarded (fun _ => Seen cpiPriv) Quotes.entry := by
  rw [entry_eq]
  exact parse_same body @body_same

end Pilot.QuoteGuard

open Lean Elab Command in
#eval show CommandElabM Unit from liftTermElabM do
  LeanSVM.Verify.Hygiene.auditNamespace "Pilot.QuoteGuard."
