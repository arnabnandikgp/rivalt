import CancelFundsRead

namespace Program.CancelDenied
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedBytes (atOffset)
open RestingBalance (opened held readWord status)
open CancelFunds (active release)
open CollectSequence (bind refused)
variable {s t u : SvmState} {p expected total amount revision risk fee : Ptr}
    {row : Raw} {j : Nat} {expired : Bool}

open CancelFundsRead (Allowed fields)

theorem invalid (no : ¬RestingRelease.Allowed revision expected risk fee total) :
    RestingCalc.release revision expected risk fee total s = .err 6025 s := by
  by_cases h : (revision == expected && revision != 0xffffffffffffffff) = true
  · have valid := h
    rw [Bool.and_eq_true,beq_iff_eq,PlaceAdvance.can] at valid
    have ok : RestingCalc.nextRevision revision expected s = .ok (revision+1) s := by
      rw [RestingCalc.nextRevision,h];rfl
    rw [RestingCalc.release,bind ok]
    by_cases can : fee ≤ 0xffffffffffffffff-risk
    · have fail : ¬risk+fee ≤ total := by
        intro le
        rw [UInt64.le_iff_toNat_le,u64_add_toNat_noWrap (PackedWalk.fits.mp can)] at le
        exact no ⟨valid.1,valid.2,le⟩
      rw [bind (show SolanaM.require (decide (fee ≤ 0xffffffffffffffff-risk)) 6025 s =
        .ok () s by rw [decide_eq_true can];rfl),RestingCalc.move,decide_eq_false fail]
      rfl
    · rw [decide_eq_false can];rfl
  · have bad : RestingCalc.nextRevision revision expected s = .err 6025 s := by
      rw [RestingCalc.nextRevision,Bool.eq_false_iff.mpr h];rfl
    rw [RestingCalc.release,refused bad]

theorem denied (im : BytesAt s p row.data) (bound : j+57 ≤ row.data.length)
    (no : ¬ Allowed row j expected total) :
    release (atOffset p j) expected total s = .err 6025 s := by
  rw [fields im bound]
  apply invalid
  rintro ⟨eq,inc,amount⟩
  rw [eq] at inc
  exact no ⟨eq,inc,amount⟩

end Program.CancelDenied
