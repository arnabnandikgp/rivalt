import CancelCrossReleaseRule

namespace Program.CancelCrossReleaseFrame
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

open CancelCrossReleaseRule (debit left eligible admitted amount checked denied)
variable (h : Input s m r i ma rec p q old)
include h

theorem rollback (err : commit m r (slot m i) p q revision (word ma 91) expired done s = .err code t)
    (original : SvmState) :
    ¬ eligible ma rec old i revision done ∧
    OwnerReceipt.visible original (commit m r (slot m i) p q revision (word ma 91) expired done s) =
      original ∧ traceOf t = traceOf s ∧ t.stackSp = s.stackSp := by
  refine ⟨?_,by rw [err];rfl,?_⟩
  · intro yes
    obtain ⟨v,ok⟩ := (admitted (expired := expired) h).mpr yes
    rw [ok] at err
    contradiction
  · by_cases yes : Allowed old (terms old) revision (word ma 91)
    · rw [checked h yes] at err
      exact (CancelCrossPostResult.rollback h err original).2.2
    · rw [denied h yes] at err
      cases err
      exact ⟨rfl,rfl⟩

variable (ok : commit m r (slot m i) p q revision (word ma 91) expired done s = .ok () t)
include ok

theorem charged :
    eligible ma rec old i revision done ∧
    CancelCrossPostFrame.Receipt s t m r i ma rec p q old revision (debit old) (left ma old) expired done ∧
    CancelCrossPostRead.Readback s t m r i ma rec (debit old) (left ma old) ∧
    (debit old).toNat = held old (terms old) ∧
    (t.readU64 (m+91)).toNat + (debit old).toNat = (s.readU64 (m+91)).toNat ∧
    (t.readU64 (slot m i+84)).toNat + (debit old).toNat = (s.readU64 (slot m i+84)).toNat ∧
    (t.readU64 (m+91)).toNat + (s.readU64 (slot m i+84)).toNat =
      (s.readU64 (m+91)).toNat + (t.readU64 (slot m i+84)).toNat := by
  have yes := (admitted h).mp ⟨t,ok⟩
  obtain ⟨release,eq⟩ := amount h yes.1
  rw [checked h yes.1] at ok
  exact ⟨yes,CancelCrossPostFrame.receipt h ok,CancelCrossPostRead.readback h ok,
    CancelCrossPostRead.reconciled h ok release eq.symm⟩

theorem once (prior : Ptr) :
    CancelFunds.active q t = .err 6025 t ∧
    CancelFunds.release q revision prior t = .err 6025 t ∧
    ∀ expected total u, CancelFunds.release q expected prior t = .ok total u →
      total = prior ∧ u = t := by
  have yes := (admitted h).mp ⟨t,ok⟩
  rw [checked h yes.1] at ok
  exact CancelCrossPostRead.noRepeat h ok prior

end Program.CancelCrossReleaseFrame
