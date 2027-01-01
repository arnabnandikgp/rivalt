import CancelCrossPathRule

namespace Program.CancelCrossPathReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementMarketMove (slot)
open PackedBytes (atOffset)
open IndividualRead (terms Codec)
open CancelCrossPath (route run)
open CancelSearchResult (Linked)
open CancelSearchRule (lookup)
open RestingBalance (opened)
open CancelRightsTime (due)
open CancelRightsBranch (needs)
open CollectSequence (bind refused)
variable {s t u : SvmState} {x m k r p q height now revision n code : Ptr}
    {ma rec old : Raw} {i : Nat} {corrected : Bool} {actor : Key}

open CancelCrossPathInput (Input selected)
variable {next : Ptr → Ptr → Bool → Bool → SolanaM Unit} {check : Ptr → SolanaM Bool}

open CancelCrossRelease (commit)
open CancelCrossReleaseRule (eligible)
open CancelCrossPathStep (enter missing)
open CancelCrossPathBranch (direct keeper reached)
open GovernInput (Frame below)
open OwnerScratch (keepInput)
variable {answer : Option Bool} {done : Bool}
open CancelCrossPathCheck (Check preserved keeperIff)
open CancelCrossReleaseRule (debit left)
open CancelCrossPathRule (Accept decision covered)
open CancelCrossReleaseFrame (charged once)

variable (h : Input s x m k r p q actor ma rec old)
include h
variable (review : needs corrected ma actor old 0 height.toNat now.toBitVec.toInt = true →
  Check s ma check answer)
include review
variable (ok : run corrected x m k r p q height now revision n check s = .ok () u)
include ok

theorem completed :
    ∃ i v used, selected ma rec old i ∧ Frame s v used ∧
      CancelCrossPostInput.Input v m r i ma rec p q old ∧
      commit m r (slot m i) p q revision (word ma 91)
        (due old 0 height.toNat now.toBitVec.toInt) true v = .ok () u := by
  obtain ⟨i,hit⟩ := reached h ok
  have src := h.post hit.2.1
  cases branch : needs corrected ma actor old 0 height.toNat now.toBitVec.toInt with
  | false =>
    rw [direct h hit branch] at ok
    have complete := covered ((charged src ok).1)
    rw [complete] at ok
    exact ⟨i,s,0,hit,⟨rfl,fun _ _ => rfl,rfl⟩,src,ok⟩
  | true =>
    rw [keeper h hit branch] at ok
    obtain ⟨done,v,prior,post⟩ := (bind_ok_iff ..).mp ok
    obtain ⟨⟨used,step⟩,room⟩ := (review branch).space _ _ prior
    have input := preserved src step room
    have live : due old 0 height.toNat now.toBitVec.toInt = false :=
      Bool.not_eq_true _ |>.mp (by
        intro expired
        simp [needs,expired] at branch)
    rw [covered (charged input post).1] at post
    exact ⟨i,v,used,hit,step,input,by rw [live];exact post⟩

theorem result :
    Accept corrected actor ma rec old height now revision n answer ∧
    ∃ i v used, selected ma rec old i ∧ Frame s v used ∧
      CancelCrossPostFrame.Receipt v u m r i ma rec p q old revision (debit old) (left ma old)
        (due old 0 height.toNat now.toBitVec.toInt) true ∧
      CancelCrossPostRead.Readback v u m r i ma rec (debit old) (left ma old) ∧
      (debit old).toNat = RestingBalance.held old (terms old) ∧
      (u.readU64 (m+91)).toNat + (debit old).toNat = (word ma 91).toNat ∧
      (∀ total, CancelFunds.release q revision total u = .err 6025 u) := by
  obtain ⟨i,v,used,hit,step,input,post⟩ := completed h review ok
  obtain ⟨_,receipt,readback,eq,sum,_⟩ := charged input post
  rw [input.cross.aggregate] at sum
  exact ⟨(decision h review).mp ⟨u,ok⟩,i,v,used,hit,step,receipt,readback,eq,sum,
    fun total => (once input post total).2.1⟩

end Program.CancelCrossPathReceipt
