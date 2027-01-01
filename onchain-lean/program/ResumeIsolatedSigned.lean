import ResumeIsolated
import ResumeIsolatedRule
import BankLayout
import SetupDispatch
import OwnerReceipt

/-! Decision and exact refusal on the serialized local-unified entry.
No validity of a margin, reserve, recovery register or authority is
assumed. Failure leaves even the uncommitted machine state unchanged. -/
namespace Program.ResumeIsolatedSigned
open LeanSVM LeanSVM.Verify BankWire ResumeIsolatedRule
open SetupDispatch (advance)
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}

abbrev signed (s : SvmState) (g : Ptr) := s.mem (g + ABI.accIsSignerOffset) != 0
def original (s : SvmState) (r : Ptr) := s.mem r == ABI.nonDupMarker
def writable (s : SvmState) (r : Ptr) := s.mem (r + ABI.accIsWritableOffset) != 0

theorem context (h : ValidSerializedInput s p xs len) (many : 16 ≤ xs.length) :
    ResumeIsolated.context (accPtr p xs 0) s = .err (roles (signed s (accPtr p xs 0))
      (original s (accPtr p xs 5)) (writable s (accPtr p xs 5))) s := by
  unfold ResumeIsolated.context
  have signer : requireSigner (accPtr p xs 0) Err.missingRequiredSignature s =
      if signed s (accPtr p xs 0) then .ok () s else .err Err.missingRequiredSignature s := by
    simp only [requireSigner,AccountView.requireSigner,AccountView.isSigner,
      rawLoadU8,Bind.bind,SolanaM.bind,Pure.pure,SolanaM.pure,SolanaM.require,
      SvmState.readU8,signed]
    split <;> rfl
  by_cases sg : signed s (accPtr p xs 0) = true
  · rw [ite_eq_left sg] at signer
    rw [advance _ signer]
    rw [advance _ (h.nextCursor_at (k := 0) (by omega))]
    rw [advance _ (h.nextCursor_at (k := 1) (by omega))]
    rw [advance _ (h.nextCursor_at (k := 2) (by omega))]
    rw [advance _ (h.nextCursor_at (k := 3) (by omega))]
    rw [advance _ (h.nextCursor_at (k := 4) (by omega))]
    rw [show 4+1 = 5 by rfl]
    cases orig : (s.mem (accPtr p xs 5) == ABI.nonDupMarker) <;>
      cases wr : (s.mem (accPtr p xs 5 + ABI.accIsWritableOffset) != 0) <;>
      simp only [roles,sg,orig,wr,Bool.false_eq_true,ite_true,ite_false,requireNonDup,AccountView.requireNonDup,requireWritable,
      AccountView.requireWritable,AccountView.isWritable,rawLoadU8,SvmState.readU8,
      Bind.bind,SolanaM.bind,Pure.pure,SolanaM.pure,SolanaM.require,SolanaM.fail,original,writable]
  · rw [ite_eq_right sg] at signer
    simp only [roles,sg,Bind.bind,SolanaM.bind,signer]
    rfl

def code (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  reason (message s p xs len) xs.length (signed s (accPtr p xs 0))
    (original s (accPtr p xs 5)) (writable s (accPtr p xs 5))

theorem receipt (h : ValidSerializedInput s p xs len) :
    ResumeIsolated.entry p s = .err (code s p xs len) s := by
  have first : Input.firstAccount p = accPtr p xs 0 := by
    unfold accPtr Input.firstAccount
    have offset : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [offset]
    exact (UInt64.add_zero _).symm
  have after : Input.skipAccounts (accPtr p xs 0) (UInt64.ofNat xs.length) s =
      .ok (afterAccsPtr p xs) s := by simpa using h.skipAccounts_valid 0 (Nat.zero_le _)
  have num : Input.numAccounts p s = .ok (UInt64.ofNat xs.length) s := by
    simp only [Input.numAccounts,rawLoadU64,h.numAccsEq]
  have size : rawLoadU64 (afterAccsPtr p xs) s = .ok len s := by
    simp only [rawLoadU64,h.ixLenEq]
  have read : rawLoadU64 (afterAccsPtr p xs+8) s =
      .ok (s.readU64 (OwnerPair.message p xs)) s := rfl
  unfold ResumeIsolated.entry code reason
  rw [advance _ num,first,advance _ after,advance _ size]
  have n : (message s p xs len).length = len.toNat := BankWire.length ..
  have width : 40 ≤ len ↔ 40 ≤ (message s p xs len).length := by
    rw [UInt64.le_iff_toNat_le,n]; rfl
  by_cases wide : 40 ≤ len
  · have allow : SolanaM.require (len >= 40) Err.invalidInstructionData s = .ok () s := by
      simp only [SolanaM.require,ge_iff_le,decide_eq_true wide,ite_true,SolanaM.pure]
    rw [advance _ allow,advance _ read,ite_eq_left (width.mp wide)]
    have hi := h.noWrap
    have last : (afterAccsPtr p xs).toNat = p.toNat+8+totalAccsBytes xs :=
      h.accPtr_toNat (Nat.le_refl _)
    have offset : (OwnerPair.message p xs).toNat = (afterAccsPtr p xs).toNat+8 :=
      u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
    have test : s.readU64 (OwnerPair.message p xs) = 0x2eec37bfb763f4fb ↔
        (message s p xs len).take 8 = selector := by
      have fit := width.mp wide
      exact AccountImage.tagEq (BankWire.image (by omega)) (by rw [BankWire.length]; omega) _
    have count : (16 : Ptr) ≤ UInt64.ofNat xs.length ↔ 16 ≤ xs.length := by
      rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.lenLt64]
      rfl
    simp only [Bind.bind,SolanaM.bind,SolanaM.require,beq_iff_eq,test,
      decide_eq_true_eq,ge_iff_le,count]
    by_cases sel : (message s p xs len).take 8 = selector
    · rw [ite_eq_left sel,ite_eq_left sel]
      by_cases enough : 16 ≤ xs.length
      · rw [ite_eq_left enough,ite_eq_left enough]
        exact context h enough
      · rw [ite_eq_right enough,ite_eq_right enough]; rfl
    · rw [ite_eq_right sel,ite_eq_right sel]; rfl
  · rw [ite_eq_right (mt width.mpr wide)]
    simp only [Bind.bind,SolanaM.bind,SolanaM.require,decide_eq_true_eq,ge_iff_le,wide,
      ite_false,SolanaM.fail]


/-- A real transaction has an original first role. Extract signer and
risk privileges from the serialized descriptors. No property of the
four requested numbers or the register tail is needed. -/
theorem profile (h : ValidSerializedInput s p xs len) (many : 16 ≤ xs.length)
    (first : (xs[0]'(by omega)).isDup = false) :
    ResumeIsolated.entry p s = .err 6000 s ↔
      40 ≤ len.toNat ∧ (message s p xs len).take 8 = selector ∧
      (xs[0]'(by omega)).isSigner ≠ 0 ∧ (xs[5]'(by omega)).isDup = false ∧
      (xs[5]'(by omega)).isWritable ≠ 0 := by
  have gov := h.slotsValid 0 (by omega)
  have risk := h.slotsValid 5 (by omega)
  rw [ValidAccSlot,ite_eq_right (by simp [first])] at gov
  rw [receipt h]
  simp only [SvmStep.err.injEq, and_true,code,ResumeIsolatedRule.profile,many,true_and]
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  rw [size]
  unfold signed original writable
  cases flag : (xs[5]'(by omega)).isDup with
  | false =>
    rw [ValidAccSlot,ite_eq_right (by simp [flag])] at risk
    simp only [SvmState.readU8] at risk gov
    simp only [gov.2.1,risk.1,risk.2.2.1,beq_self_eq_true,
      bne_iff_ne,true_and]
  | true =>
    rw [ValidAccSlot,ite_eq_left flag] at risk
    simp only [SvmState.readU8] at risk
    simp only [risk.1,beq_iff_eq,risk.2,Bool.true_eq_false,false_and,and_false]

/-- A failed dispatch cannot consume settlement, change holds, clear
an incident, advance an epoch or invalidate any other certificate. -/
theorem unchanged (h : ValidSerializedInput s p xs len) {fault : Ptr}
    (result : ResumeIsolated.entry p s = .err fault t) :
    t = s ∧ ∀ invariant : SvmState → Prop, invariant s → invariant t := by
  rw [receipt h] at result
  cases result
  exact ⟨rfl,fun _ ok => ok⟩

/-- Admission is empty, including fully signed private controls. -/
theorem complete (h : ValidSerializedInput s p xs len) :
    (∃ post, ResumeIsolated.entry p s = .ok () post) ↔ False := by
  simp [receipt h]

theorem refused (h : ValidSerializedInput s p xs len) :
    ∃ fault, fault ≠ Err.success ∧ ResumeIsolated.entry p s = .err fault s ∧
      OwnerEvents.observed (ResumeIsolated.entry p s) = OwnerEvents.traceOf s ∧
      OwnerReceipt.visible s (ResumeIsolated.entry p s) = s := by
  rw [receipt h]
  exact ⟨code s p xs len,nonzero _ _ _ _ _,rfl,rfl,rfl⟩

end Program.ResumeIsolatedSigned
