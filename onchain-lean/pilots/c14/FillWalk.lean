import FillCall
import FillPost

/-! A full, nonduplicate record of the required length advances the
serialized cursor to the next checked slot. Only book, price and producer
accounts can cross the call boundary. -/
set_option autoImplicit false
set_option maxRecDepth 8192
set_option maxHeartbeats 2200000
namespace Pilot.FillProof
open LeanSVM LeanSVM.Verify LeanSVM.Compiler LeanSVM.Compiler.CpiSafe
open LeanSVM.Compiler.CpiClear LeanSVM.Compiler.CpiContract LeanSVM.Compiler.LowerStackCell
open LeanSVM.Verify.CpiSafeBound LeanSVM.Verify.CpiSafeParse LeanSVM.Verify.CpiSafeEntry
open LeanSVM.Verify.CpiSafePda LeanSVM.Verify.CpiSafeFrame LeanSVM.Verify.CpiSafeRaw
open LeanSVM.Verify.CpiSafeSeeds LeanSVM.Verify.CpiInvokeAuto LeanSVM.Compiler.CompileProofs
open LeanSVM.Verify.CpiInvokeClear LeanSVM.Compiler.RuntimeCpiPrivacy
open Pilot.QuoteGuard Pilot.Fill

variable {s : SvmState} {specs : List SerializedAccSpec} {len : UInt64}

def Located (specs : List SerializedAccSpec) (a : Ptr) : Prop :=
  ∃ i, i < specs.length ∧ dupAt specs i = false ∧ a = accPtr ACC_MEM_LO specs i

theorem start (specs : List SerializedAccSpec) :
    accPtr ACC_MEM_LO specs 0 = ACC_MEM_LO + 8 := by
  unfold accPtr
  have z : accOffsetNat specs 0 = 0 := by cases specs <;> rfl
  rw [z]; rfl

theorem advance [GuardCode] {k : Unit → SolanaM Unit} {i : Nat} {a n b : Ptr}
    (valid : ValidSerializedInput s ACC_MEM_LO specs len)
    (count : 38 = specs.length) (hi : i < 38)
    (here : accPtr ACC_MEM_LO specs i = a)
    (stride : a + ((n + ABI.accStrideRoundAdd) &&& ABI.align8Mask) = b)
    (rest : accPtr ACC_MEM_LO specs (i+1) = b → Located specs a → Same (Seen cpiPriv) (k ()) s) :
    Same (Seen cpiPriv) (Fill.size a n >>= k) s := by
  have quiet : Quiet (Fill.size a n) :=
    (Before.nondup (n := 0) _ _).quiet.bind fun _ => (loadU64_quiet _).bind fun _ => require_quiet _ _
  refine quiet_bind quiet fun u t run _ => ?_
  cases u
  unfold Fill.size check at run
  obtain ⟨_, v, nd, more⟩ := (bind_ok_iff ..).mp run
  obtain ⟨marker, rfl⟩ := (AccountView.requireNonDup_ok_iff ..).mp nd
  obtain ⟨x, w, read, test⟩ := (bind_ok_iff ..).mp more
  obtain ⟨rfl, rfl⟩ := (rawLoadU64_ok_iff ..).mp read
  obtain ⟨ok, rfl⟩ := (require_ok_iff ..).mp test
  have lt : i < specs.length := count ▸ hi
  have eq := ((nextCursor_ok_iff ..).mp (valid.nextCursor_at lt)).2
  rw [here, SvmState.readU8, ite_eq_left (beq_iff_eq.mpr marker), beq_iff_eq.mp ok, stride] at eq
  refine rest eq ⟨i, lt, ?_, here.symm⟩
  simp only [dupAt, List.getElem?_eq_getElem lt, Option.map_some, Option.getD_some]
  exact nonDup_of_marker_on_validInput valid lt (here.symm ▸ marker)

theorem assembled {accs : List AccountView} (valid : ValidSerializedInput s ACC_MEM_LO specs len)
    (records : s.callerSlots = callerSlotsOfSpecs ACC_MEM_LO specs) (sp : s.stackSp = stackCell)
    (seen : ∀ a ∈ accs, Located specs a) : Holds accs s := by
  refine ⟨⟨?_, ?_, ?_⟩, by rw [sp]; exact Nat.le_refl _⟩
  · rw [records]
    exact slot_of_valid valid
  · intro a ha
    obtain ⟨i, hi, ni, rfl⟩ := seen a ha
    exact (parsed_account valid hi ni records).1
  · intro a ha b hb
    obtain ⟨i, hi, ni, rfl⟩ := seen a ha
    obtain ⟨j, hj, nj, rfl⟩ := seen b hb
    exact parsed_apart valid hi hj ni nj records

def passed : List AccountView :=
  [ACC_MEM_LO + 168840, ACC_MEM_LO + 273144, ACC_MEM_LO + 284104, ACC_MEM_LO + 336568,
   ACC_MEM_LO + 440872, ACC_MEM_LO + 451832, ACC_MEM_LO + 504296, ACC_MEM_LO + 515256]

end Pilot.FillProof
