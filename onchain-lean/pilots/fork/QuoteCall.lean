import QuoteFrame

/-! Guard each maker call, leaving the accounts available to the next call.
A refusal at any point stops this continuation. -/
set_option autoImplicit false
namespace Pilot.QuoteGuard
open LeanSVM LeanSVM.Verify LeanSVM.Compiler LeanSVM.Compiler.CpiSafe
open LeanSVM.Compiler.CpiClear LeanSVM.Compiler.CpiContract LeanSVM.Compiler.LowerStackCell
open LeanSVM.Verify.CpiSafeBound LeanSVM.Verify.CpiSafeParse LeanSVM.Verify.CpiSafeEntry
open LeanSVM.Verify.CpiSafePda LeanSVM.Verify.CpiSafeFrame LeanSVM.Verify.CpiSafeRaw
open LeanSVM.Verify.CpiSafeSeeds LeanSVM.Verify.CpiInvokeAuto LeanSVM.Compiler.CompileProofs

open LeanSVM.Verify.CpiInvokeClear LeanSVM.Compiler.RuntimeCpiPrivacy

def layout (buf book price : Ptr) :=
  metasFirstLayout buf [(book, 0, 0), (price, 0, 0)] [book, price]

def validate (book price producer leg : Ptr) : SolanaM Unit := do
  SolanaM.require (← AccountView.isExecutable producer) Err.incorrectProgramId
  SolanaM.require (← pubkeyEq (AccountView.ownerPtr book) (AccountView.keyPtr producer)) Err.illegalOwner
  SolanaM.require (← pubkeyEq (AccountView.ownerPtr price) (AccountView.keyPtr producer)) Err.illegalOwner
  SolanaM.require ((← loadU64 leg 0) == 0x7bd59286f76d2a95) Err.invalidInstructionData

def receive (buf producer leg rc : Ptr) : SolanaM UInt64 := do
  SolanaM.require (rc == 0) rc
  let count ← sysGetReturnData (buf + 184) 166 (buf + 352)
  SolanaM.require (count == 166) Err.invalidAccountData
  SolanaM.require (← pubkeyEq (buf + 352) (AccountView.keyPtr producer)) Err.incorrectProgramId
  sysMemcmp (buf + 184) (leg + 8) 166 (buf + 384)
  SolanaM.require ((← loadU32 (buf + 384) 0) == 0) Err.invalidAccountData
  return ← loadU64 (buf + 184) 142

theorem split_confirm (book price producer leg : Ptr) (next : UInt64 → SolanaM Unit) :
    (Quotes.confirm book price producer leg >>= next) =
      (validate book price producer leg >>= fun _ =>
       stackAlloc 392 >>= fun buf =>
       marshalLayout .metasFirst (layout buf book price) producer ⟨leg, 142⟩ >>= fun _ =>
       sysInvokeSignedC buf (buf + 72) 2 0 0 >>= fun rc =>
       receive buf producer leg rc >>= next) := by
  unfold Quotes.confirm validate receive layout metasFirstLayout marshalLayout
  simp only [writeMetasList, writeInfosList, bind_assoc, bind_pure_unit, UInt64.add_assoc, UInt64.reduceAdd]
  rfl

theorem validate_local (book price producer leg : Ptr) : LocalStep (validate book price producer leg) := by
  have executable : LocalStep (AccountView.isExecutable producer) :=
    ⟨fun _ _ _ => rfl, fun s _ _ run => by cases run; exact .refl _⟩
  unfold validate
  exact executable.bind fun _ => (need _ _).bind fun _ => (key _ _).bind fun _ =>
    (need _ _).bind fun _ => (key _ _).bind fun _ => (need _ _).bind fun _ =>
    (load64 _).bind fun _ => need _ _

theorem receive_local {buf : Ptr} (producer leg rc : Ptr) (room : buf.toNat + 392 ≤ ACC_MEM_LO.toNat) :
    LocalStep (receive buf producer leg rc) := by
  have bound := ACC_MEM_LO.toNat_lt
  have offset : ∀ i : UInt64, i.toNat ≤ 384 → (buf + i).toNat = buf.toNat + i.toNat := by
    intro i fits
    rw [UInt64.toNat_add, Nat.mod_eq_of_lt (by omega)]
  have word (a o : Ptr) : LocalStep (loadU32 a o) :=
    ⟨fun _ _ _ => rfl, fun s _ _ run => by cases run; exact .refl _⟩
  unfold receive
  refine (need _ _).bind fun _ => (reply _ _ _ ?_ ?_).bind fun _ => (need _ _).bind fun _ =>
    (key _ _).bind fun _ => (need _ _).bind fun _ => (compare _ _ _ _ ?_).bind fun _ =>
    (word _ _).bind fun _ => (need _ _).bind fun _ => (load64 _).bind fun _ => pure_step _
  · rw [offset _ (by decide)]
    change buf.toNat + 184 + 166 ≤ _
    omega
  · rw [offset _ (by decide)]
    change buf.toNat + 352 + 32 ≤ _
    omega
  · rw [offset _ (by decide)]
    change buf.toNat + 384 + 4 ≤ _
    omega

theorem confirm [GuardCode] {s : SvmState} {accs : List AccountView} {book price producer leg : Ptr}
    {next : UInt64 → SolanaM Unit} (holds : Holds accs s)
    (bookIn : book ∈ accs) (priceIn : price ∈ accs) (producerIn : producer ∈ accs)
    (legLo : ACC_MEM_LO.toNat ≤ leg.toNat) (legHi : leg.toNat + 142 ≤ 2 ^ 64)
    (room : AllocBound.frameTop callDepthCpi + 392 ≤ s.stackSp.toNat)
    (rest : ∀ x t, Holds accs t → t.stackSp = s.stackSp - 392 → Same (Seen cpiPriv) (next x) t) :
    Same (Seen cpiPriv) (Quotes.confirm book price producer leg >>= next) s := by
  rw [split_confirm]
  refine local_step holds (validate_local ..) fun _ v old stack => ?_
  refine quiet_bind (stackAlloc_quiet _) fun buf t alloc _ => ?_
  obtain ⟨hp, rfl⟩ := (stackAlloc_ok_iff ..).mp alloc
  have ptr : buf = s.stackSp - 392 := by rw [hp, stack]; rfl
  have pos : buf.toNat + 392 = s.stackSp.toNat := by
    have le : (392 : UInt64) ≤ s.stackSp := UInt64.le_iff_toNat_le.mpr (by change 392 ≤ _; omega)
    rw [ptr, UInt64.toNat_sub_of_le _ _ le]
    change s.stackSp.toNat - 392 + 392 = _
    omega
  have top := holds.stack
  have bound : stackCell.toNat ≤ ACC_MEM_LO.toNat := by decide
  have current : Holds accs {v with stackSp := buf} :=
    old.of_same (fun _ _ => rfl) rfl (show buf.toNat ≤ stackCell.toNat by omega)
  have fits : (layout buf book price).Fits buf s.stackSp :=
    CpiBufLayout.Fits.of_metasFirst (Nat.le_refl _) (by change buf.toNat + 40 + 16 * 2 + 56 * 2 ≤ _; omega)
      (Nat.le_trans top (by decide)) (by change 2 ≤ 255; decide) (by change 2 ≤ 255; decide)
  have visible : SpanVis cpiPriv leg 142 := by
    intro off h priv
    have high := cpiPriv_below_acc _ priv
    rw [u64_add_ofNat_toNat_noWrap (by omega)] at high
    omega
  have floor : AllocBound.frameTop callDepthCpi ≤ buf.toNat := Nat.le_of_add_le_add_right (pos.symm ▸ room)
  refine call_then_visible (C := Seen cpiPriv) (fun _ _ h => h) (order := .metasFirst)
    (ix := ⟨leg, 142⟩) (next := fun rc => receive buf producer leg rc >>= next)
    current fits rfl top producerIn ?_ ?_ floor visible (SeedsKept.none _ _ 0) ?_
  · intro e h
    change e ∈ [(book, 0, 0), (price, 0, 0)] at h
    simp only [List.mem_cons, List.not_mem_nil, or_false] at h
    rcases h with rfl | rfl
    · exact bookIn
    · exact priceIn
  · intro a h
    change a ∈ [book, price] at h
    simp only [List.mem_cons, List.not_mem_nil, or_false] at h
    rcases h with rfl | rfl
    · exact bookIn
    · exact priceIn
  · intro rc w hw sw _ _
    exact local_step hw (receive_local _ _ _ (by omega)) fun x t ht st => rest x t ht (st.trans (sw.trans ptr))

end Pilot.QuoteGuard
