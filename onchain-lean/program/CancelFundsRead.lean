import CancelFunds
import RestingRelease
import RestingBalance

namespace Program.CancelFundsRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedBytes (atOffset)
open RestingBalance (opened held readWord status)
open CancelFunds (active release)
open CollectSequence (bind refused)
variable {s t u : SvmState} {p expected total amount revision risk fee : Ptr}
    {row : Raw} {j : Nat} {expired : Bool}

def Allowed (row : Raw) (j : Nat) (expected total : Ptr) :=
  word row (j+8) = expected ∧ expected.toNat + 1 < 2^64 ∧ held row j ≤ total.toNat

variable (im : BytesAt s p row.data) (bound : j+57 ≤ row.data.length)
include im bound

theorem live :
    active (atOffset p j) s = .ok () t ↔ opened row j ∧ t = s := by
  rw [active,bind (readWord im bound 16 (by decide)),bind (readWord im bound 24 (by decide)),
    bind (readWord im bound 32 (by decide)),bind (readWord im bound 40 (by decide)),
    bind (status im bound)]
  simp only [require_ok_iff,opened,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,and_assoc]
  rfl

theorem inactive (no : ¬opened row j) :
    active (atOffset p j) s = .err 6025 s := by
  rw [active,bind (readWord im bound 16 (by decide)),bind (readWord im bound 24 (by decide)),
    bind (readWord im bound 32 (by decide)),bind (readWord im bound 40 (by decide)),
    bind (status im bound)]
  have e : ((byte row (j+56) == 1) && decide (0 < word row (j+32)) &&
      decide (word row (j+32) ≤ word row (j+16)) &&
      decide (word row (j+40) ≤ word row (j+24))) = false := by
    apply Bool.eq_false_iff.mpr
    simpa only [ne_eq,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,and_assoc,opened] using no
  erw [e]
  rfl

theorem fields :
    release (atOffset p j) expected total s =
      RestingCalc.release (word row (j+8)) expected (word row (j+40)) (word row (j+48)) total s := by
  rw [release,bind (readWord im bound 8 (by decide)),bind (readWord im bound 40 (by decide)),
    bind (readWord im bound 48 (by decide))]
  rfl

theorem released :
    release (atOffset p j) expected total s = .ok amount t ↔
      Allowed row j expected total ∧ amount.toNat + held row j = total.toNat ∧ t = s := by
  rw [fields im bound,RestingRelease.released]
  unfold Allowed RestingRelease.Allowed held
  by_cases eq : word row (j+8) = expected
  · rw [eq]
  · simp only [eq,false_and]

theorem possible : (∃ amount, release (atOffset p j) expected total s = .ok amount s) ↔
    Allowed row j expected total := by
  constructor
  · rintro ⟨a,op⟩
    exact ((released im bound).mp op).1
  · intro yes
    have le := yes.2.2
    have hi := total.toNat_lt
    refine ⟨UInt64.ofNat (total.toNat - held row j),(released im bound).mpr ⟨yes,?_,rfl⟩⟩
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    omega

end Program.CancelFundsRead
