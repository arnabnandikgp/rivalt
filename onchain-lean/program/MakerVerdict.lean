import MakerDecision

namespace Program.MakerVerdict
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic

open MakerDecision

theorem decoded (xs : Bytes) (i : Nat) :
    (UInt64.ofNat (Wire.read xs i 8)).toNat = Wire.read xs i 8 := by
  rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (show Wire.read xs i 8 < 2^64 from
    OwnerDelegate.readBound xs i 8)]

theorem clock (h : Input s actor book acc ix clk e who b a msg) :
    (BitVec.ofInt 64 e.unix).toInt = e.unix := by
  have eq : (s.readU64 (clk+32)).toBitVec.toInt = e.unix := h.clock.now
  rw [← eq,BitVec.ofInt_toInt]

theorem decision (h : Input s actor book acc ix clk e who b a msg) :
    MakerDecision.error e who b a (terms msg) = none ↔
      MakerRule.authorized e who b = true ∧ current e (terms msg) b a = true := by
  rw [MakerDecision.error,MakerChecks.ok]
  exact MakerChecks.decision h.signer (clock h) (decoded _ _) (decoded _ _) (decoded _ _)
    (decoded _ _) (decoded _ _) (decoded _ _)

theorem committed (h : Input s actor book acc ix clk e who b a msg)
    (good : MakerDecision.error e who b a (terms msg) = none) :
    ∃ t, checks actor book acc ix clk s = .ok () t ∧
      MakerCommit.Result s t (data acc) e (terms msg) b a := by
  rw [step h,good]
  rw [MakerDecision.error,MakerChecks.ok] at good
  exact MakerCommit.committed h.commit
    (MakerChecks.words (clock h) (decoded _ _) (decoded _ _) (decoded _ _) good)

theorem refused (h : Input s actor book acc ix clk e who b a msg)
    (bad : MakerDecision.error e who b a (terms msg) = some code) :
    checks actor book acc ix clk s = .err code s := by
  rw [step h,bad]

end Program.MakerVerdict
