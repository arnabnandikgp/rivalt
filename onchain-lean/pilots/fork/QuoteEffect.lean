import QuoteCall
import QuoteRead

/-! A successful reply decoder checks the entire response against its own
leg and extracts the gross from the checked bytes. -/
set_option autoImplicit false
namespace Pilot.QuoteGuard
open LeanSVM LeanSVM.Verify LeanSVM.Verify.CpiSafeParse

def gross (data : List UInt8) : UInt64 := byteArrayReadU64 ⟨data.toArray⟩ 142

structure Accepted (s : SvmState) (producer leg amount : Ptr) : Prop where
  full : s.returnData.length = 166
  key : pad32 s.returnDataProgramId = s.readBytes (AccountView.keyPtr producer) 32
  payload : s.returnData = s.readBytes (leg + 8) 166
  amountEq : amount = gross s.returnData

private theorem amount_of_copy {s : SvmState} {p : Ptr} {data : List UInt8}
    (read : s.readBytes p 166 = data) : s.readU64 (p + 142) = gross data := by
  subst data
  rw [SvmState.readBytes_eq_memReadBytes]
  exact u64_at s p (o := 142) (n := 166) (by decide)

set_option maxHeartbeats 600000 in
theorem accepted {s z : SvmState} {buf producer leg rc amount : Ptr}
    (layout : ReplyLayout buf (AccountView.keyPtr producer) leg)
    (size : s.returnData.length < 2 ^ 64)
    (run : receive buf producer leg rc s = .ok amount z) :
    rc = 0 ∧ Accepted s producer leg amount := by
  unfold receive at run
  obtain ⟨_, s₀, ok₀, r₁⟩ := (bind_ok_iff ..).mp run
  obtain ⟨success, s0⟩ := (require_ok_iff ..).mp ok₀
  subst s₀
  obtain ⟨n, t, get, r₂⟩ := (bind_ok_iff ..).mp r₁
  obtain ⟨_, t₀, ok₁, r₃⟩ := (bind_ok_iff ..).mp r₂
  obtain ⟨count, t0⟩ := (require_ok_iff ..).mp ok₁
  subst t₀
  have len : n = 166 := beq_iff_eq.mp count
  subst n
  obtain ⟨full, copied, key, program, expected⟩ := copy_reply layout size get
  obtain ⟨_, v, same, r₄⟩ := (bind_ok_iff ..).mp r₃
  obtain ⟨eq, matchKey⟩ := ReplyCheck.producer same
  subst v
  obtain ⟨_, t₁, ok₂, r₅⟩ := (bind_ok_iff ..).mp r₄
  obtain ⟨yes, t1⟩ := (require_ok_iff ..).mp ok₂
  subst t₁
  obtain ⟨⟨⟩, u, cmp, r₆⟩ := (bind_ok_iff ..).mp r₅
  obtain ⟨m, u₀, read, r₇⟩ := (bind_ok_iff ..).mp r₆
  obtain ⟨meq, u0⟩ := (loadU32_ok_iff ..).mp read
  subst m u₀
  obtain ⟨_, u₁, ok₃, r₈⟩ := (bind_ok_iff ..).mp r₇
  obtain ⟨zero, u1⟩ := (require_ok_iff ..).mp ok₃
  subst u₁
  obtain ⟨amt, last⟩ := (loadU64_ok_iff ..).mp r₈
  subst amount
  refine ⟨beq_iff_eq.mp success, full, key.symm.trans ((matchKey.mp yes).trans program), ?_, ?_⟩
  · have isZero : u.readU32 (buf + 384) = 0 := by
      simpa only [UInt64.add_zero] using beq_iff_eq.mp zero
    exact copied.symm.trans (((ReplyCheck.compared cmp).mp isZero).trans expected)
  · have room : buf.toNat + 392 ≤ 2 ^ 64 := Nat.le_trans layout.request
      (Nat.le_trans (Nat.le_add_right _ 174) layout.legFits)
    exact (price_kept room cmp).trans (amount_of_copy copied)

end Pilot.QuoteGuard
