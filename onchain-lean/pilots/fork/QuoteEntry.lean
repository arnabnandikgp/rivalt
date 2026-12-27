import QuotePair
import LeanSVM.Svm.ElfStepBridge

/-! A successful execution of the certified ELF has a concrete parsed
two-maker trace and returns the source result, including the producer. -/
set_option autoImplicit false
namespace Pilot.QuoteGuard
open LeanSVM LeanSVM.Verify LeanSVM.Svm LeanSVM.Compiler
open LeanSVM.Compiler.ExecutionContract LeanSVM.Compiler.ProgramRefinement
open LeanSVM.Compiler.LowerObservation LeanSVM.SBPF.AssembleSound
open LeanSVM.Verify.CpiSafeEntry LeanSVM.Verify.CpiSafeParse LeanSVM.Verify.CpiSafeBound
open LeanSVM.Verify.CpiInvokeAuto

def Success (s z : SvmState) : Prop :=
  ∃ b₁ p₁ a b₂ p₂ b ix pid,
    Input.parseStrict6 ACC_MEM_LO Err.invalidAccountData s = .ok (b₁, p₁, a, b₂, p₂, b, ix, pid) s ∧
    s.readU64 ACC_MEM_LO = 6 ∧ ix.len = 452 ∧ Pair b₁ p₁ a b₂ p₂ b ix s z

private theorem window {s : SvmState} {a : Ptr} (at_ : InputAccount s a) :
    AccWindow a ∧ ACC_MEM_LO.toNat ≤ a.toNat := by
  have low := at_.low
  obtain ⟨_, _, high, _⟩ := at_.recorded
  have gap : STACK_MEM_HI.toNat ≤ ACC_MEM_LO.toNat := by decide
  exact ⟨⟨by omega, by omega⟩, low⟩

private theorem placed {s : SvmState} {book price producer leg : Ptr}
    (b : InputAccount s book) (p : InputAccount s price) (m : InputAccount s producer)
    (lo : ACC_MEM_LO.toNat ≤ leg.toNat) (hi : leg.toNat + 174 ≤ 2 ^ 64) :
    Leg book price producer leg :=
  ⟨(window b).1, (window p).1, (window m).2, (window m).1.2, lo, hi⟩

private theorem spans {a : Ptr} (lo : ACC_MEM_LO.toNat ≤ a.toNat) (hi : a.toNat + 452 < 2 ^ 64) :
    ACC_MEM_LO.toNat ≤ (a + 104).toNat ∧ (a + 104).toNat + 174 ≤ 2 ^ 64 ∧
    ACC_MEM_LO.toNat ≤ (a + 104 + 174).toNat ∧ (a + 104 + 174).toNat + 174 ≤ 2 ^ 64 := by
  have x : (a + 104).toNat = a.toNat + 104 := u64_add_ofNat_toNat_noWrap (k := 104) (by omega)
  have y : (a + 104 + 174).toNat = (a + 104).toNat + 174 :=
    u64_add_ofNat_toNat_noWrap (k := 174) (by omega)
  omega

set_option maxHeartbeats 800000 in
theorem source {s z : SvmState} {specs : List SerializedAccSpec} {len : UInt64}
    (valid : ValidSerializedInput s ACC_MEM_LO specs len)
    (slots : s.callerSlots = callerSlotsOfSpecs ACC_MEM_LO specs) (stack : s.stackSp = stackCell)
    (run : Quotes.entry ACC_MEM_LO s = .ok () z) : Success s z := by
  rw [entry_eq] at run
  unfold parsed at run
  obtain ⟨n, s₁, read, r₁⟩ := (bind_ok_iff ..).mp run
  obtain ⟨hn, e₁⟩ := (rawLoadU64_ok_iff ..).mp read
  subst s₁ n
  obtain ⟨_, s₂, test, r₂⟩ := (bind_ok_iff ..).mp r₁
  obtain ⟨count, e₂⟩ := (require_ok_iff ..).mp test
  subst s₂
  obtain ⟨⟨b₁, p₁, a, b₂, p₂, b, ix, pid⟩, s₃, parse, r₃⟩ := (bind_ok_iff ..).mp r₂
  obtain ⟨eq, enough, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, n0, n1, n2, n3, n4, n5⟩ :=
    valid.parseStrict6_ok parse
  subst s₃
  obtain ⟨_, s₄, check, r₄⟩ := (bind_ok_iff ..).mp r₃
  obtain ⟨length, e₄⟩ := (require_ok_iff ..).mp check
  subst s₄
  have size : len = 452 := beq_iff_eq.mp length
  have located (k : Nat) (h : k < specs.length) (fresh : (specs[k]'h).isDup = false) :
      InputAccount s (accPtr ACC_MEM_LO specs k) := by
    exact (parsed_account valid h (by simpa [dupAt, h] using fresh) slots).1
  have bounds := payload valid size
  obtain ⟨lo₁, hi₁, lo₂, hi₂⟩ := spans bounds.1 bounds.2
  refine ⟨_, _, _, _, _, _, _, _, parse, beq_iff_eq.mp count, size, pair stack ?_ ?_ r₄⟩
  · exact placed (located 0 (by omega) n0) (located 1 (by omega) n1) (located 2 (by omega) n2) lo₁ hi₁
  · exact placed (located 3 (by omega) n3) (located 4 (by omega) n4) (located 5 (by omega) n5) lo₂ hi₂

def Outcome (s : SvmState) (z : Output) : Prop :=
  ∃ post, Quotes.entry ACC_MEM_LO s = .ok () post ∧ Success s post ∧
    z.finalHost.cpiCalls = post.cpiCalls ∧ z.finalHost.returnData = post.returnData ∧
    z.finalHost.returnDataProgramId = post.returnDataProgramId ∧ z.finalHost.logs = post.logs

theorem machine {so : ByteArray} (elf : CertifiedElf so Quotes.entry) (outputs : CertifiedOutputs so Quotes.entry)
    {c metas signers data progId cpi linked returns z}
    (ran : ElfRan so c metas signers data progId cpi linked returns z) :
    Outcome (instrStart c metas signers data progId cpi linked returns) z := by
  let s := instrStart c metas signers data progId cpi linked returns
  cases h : Quotes.entry ACC_MEM_LO s with
  | err code post => exact (elf.err _ _ _ _ _ _ _ _ _ _ _ ran.solana h ran.runs ran.succeeded).elim
  | ok result post =>
    cases result
    have mem : AccMemEq s (serializeTx c metas signers data progId) := fun _ _ => rfl
    have valid := validSerializedInput_of_accMemEq mem (serializeTx_valid_input c metas signers data progId
      ran.solana.bounds.1 ran.solana.bounds.2.1 ran.solana.bounds.2.2)
    obtain ⟨out, halts, _, _, agree⟩ := outputs _ _ _ _ _ _ _ _ _ ran.solana h
    rw [rawMachineHalts_deterministic _ _ _ _ _ ran.runs halts]
    exact ⟨post, h, source valid rfl rfl h, agree⟩

end Pilot.QuoteGuard

open Lean Elab Command in
#eval show CommandElabM Unit from liftTermElabM do
  LeanSVM.Verify.Hygiene.auditNamespace "Pilot.QuoteGuard."
