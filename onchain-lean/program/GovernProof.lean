import Govern
import OwnerDelegate
import Venue.GovernContract
import LeanSVM.Verify.Layout

/-! Compare the governance program subroutines with host rules under
explicit input memory assumptions. Errors retain the scratch state so
transactional rollback remains a separate runtime obligation. -/
namespace Program.GovernProof
open LeanSVM LeanSVM.Verify Venue Venue.CashWire

def Success (step : SvmStep Unit) : Prop := ∃ post, step = .ok () post

theorem statusStep (s : SvmState) (st ix : Ptr) (fits : st.toNat + 51 ≤ 2^64) :
    Govern.setStatus st ix s =
    let new := s.readU8 (ix+16)
    let rev := s.readU64 (st+42)
    let changed := s.writeU8 (st+50) new
    if rev == s.readU64 (ix+8) && Governance.transition (s.readU8 (st+50)) new then
      match Transfer.next rev with
      | none => .err 6010 changed
      | some n => .ok () (changed.writeU64 (st+42) n)
    else .err 6007 s := by
  have keep := readU64_writeU8_field_disj s st 42 50 (s.readU8 (ix+16)) (by decide)
    (by change st.toNat + 42 + 8 ≤ 2^64; omega) fits
  have legal : Govern.legalStatus = Governance.transition := rfl
  by_cases pass : (s.readU64 (st+42) == s.readU64 (ix+8) &&
    Governance.transition (s.readU8 (st+50)) (s.readU8 (ix+16))) = true <;>
    simp only [Govern.setStatus,legal,Bind.bind,SolanaM.bind,
    loadU8,rawLoadU8,loadU64,rawLoadU64,storeU8,rawStoreU8,SolanaM.require,pass,Bool.false_eq_true,ite_true,ite_false,
    SolanaM.pure,SolanaM.fail,OwnerProof.bumpStep,keep] <;> rfl

theorem statusAgreement (s : SvmState) (st ix : Ptr) (a : Raw) (fits : st.toNat + 51 ≤ 2^64)
    (state : s.readU8 (st+50) = byte a 50) (rev : s.readU64 (st+42) = word a 42) :
    Success (Govern.setStatus st ix s) ↔
      ∃ post, Governance.setStatus a (s.readU64 (ix+8)) (s.readU8 (ix+16)) = some post := by
  rw [statusStep s st ix fits]
  simp only [state,rev,Success,Governance.setStatus]
  by_cases h : (word a 42 == s.readU64 (ix+8) &&
      Governance.transition (byte a 50) (s.readU8 (ix+16))) = true
  · have hh := h
    simp only [Bool.and_eq_true,beq_iff_eq] at hh
    have eq := hh.1
    rw [eq]
    cases Transfer.next (s.readU64 (ix+8)) <;> simp [hh.2,Option.bind_eq_some_iff,OwnerContract.guarded]
  · simp [h,Option.bind_eq_some_iff,OwnerContract.guarded]

theorem statusReadback (s : SvmState) (st ix : Ptr) (fits : st.toNat + 51 ≤ 2^64)
    {post : SvmState} (ok : Govern.setStatus st ix s = .ok () post) :
    (post.readU64 (st+42)).toNat = (s.readU64 (st+42)).toNat + 1 ∧
    post.readU8 (st+50) = s.readU8 (ix+16) ∧
    Governance.transition (s.readU8 (st+50)) (post.readU8 (st+50)) = true := by
  rw [statusStep s st ix fits] at ok
  dsimp only at ok
  split at ok
  · rename_i legal
    simp only [Bool.and_eq_true] at legal
    split at ok
    · contradiction
    · next n hn =>
      cases ok
      rw [SvmState.readU64_writeU64_same,
        readU8_writeU64_field_disj _ st 50 42 _ (by decide) fits
          (by change st.toNat + 42 + 8 ≤ 2^64; omega),
        readU8_writeU8_same]
      exact ⟨Transfer.next_iff.mp hn,rfl,legal.2⟩
  · contradiction

end Program.GovernProof
