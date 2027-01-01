import CancelCrossRelease
import CancelCrossPostRead
import CancelDenied

namespace Program.CancelCrossReleaseRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementMarketMove (slot)
open PackedBytes (atOffset)
open IndividualRead (terms)
open CancelCrossPostInput (Input)
open CancelCrossRelease (commit)
open CancelCrossPost (write)
open CancelFundsRead (Allowed)
open RestingBalance (held)
open CollectSequence (bind refused)
variable {s t u : SvmState} {m r p q revision code : Ptr}
    {ma rec old : Raw} {i : Nat} {expired done : Bool}

/-- Values derived from the initial serialized accounts. These are used
only after checking that the entire remainder fits the old aggregate. -/
def debit (old : Raw) := UInt64.ofNat (held old (terms old))
def left (ma old : Raw) := word ma 91 - debit old

def eligible (ma rec old : Raw) (i : Nat) (revision : Ptr) (done : Bool) :=
  Allowed old (terms old) revision (word ma 91) ∧
  CancelCrossResult.allowed ma rec i (debit old) done

variable (h : Input s m r i ma rec p q old)
include h

theorem amount (valid : Allowed old (terms old) revision (word ma 91)) :
    CancelFunds.release q revision (word ma 91) s = .ok (left ma old) s ∧
    word ma 91 - left ma old = debit old := by
  have le := valid.2.2
  have limit := (word ma 91).toNat_lt
  have exactAmount : (debit old).toNat = held old (terms old) := by
    rw [debit,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have next : (left ma old).toNat = (word ma 91).toNat - held old (terms old) := by
    rw [left,u64_sub_toNat_noWrap (by omega),exactAmount]
  have room : terms old+57 ≤ old.data.length := by
    rw [h.length];exact IndividualRead.room h.codec
  rw [h.offset,CancelFundsRead.released h.row room]
  refine ⟨⟨valid,by omega,rfl⟩,UInt64.toNat_inj.mp ?_⟩
  rw [u64_sub_toNat_noWrap (by omega)]
  omega

theorem checked (valid : Allowed old (terms old) revision (word ma 91)) :
    commit m r (slot m i) p q revision (word ma 91) expired done s =
      write m r (slot m i) p q revision (debit old) (left ma old) expired done s := by
  obtain ⟨release,eq⟩ := amount h valid
  rw [commit,bind release,eq]

theorem denied (no : ¬Allowed old (terms old) revision (word ma 91)) :
    commit m r (slot m i) p q revision (word ma 91) expired done s = .err 6025 s := by
  have room : terms old+57 ≤ old.data.length := by
    rw [h.length];exact IndividualRead.room h.codec
  rw [commit,h.offset,refused (CancelDenied.denied h.row room no)]

theorem admitted :
    (∃ t, commit m r (slot m i) p q revision (word ma 91) expired done s = .ok () t) ↔
      eligible ma rec old i revision done := by
  by_cases yes : Allowed old (terms old) revision (word ma 91)
  · simp only [checked h yes,CancelCrossPostResult.admitted h,eligible,yes,true_and]
  · simp [denied h yes,eligible,yes]

end Program.CancelCrossReleaseRule
