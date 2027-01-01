import CancelCrossPathStep

namespace Program.CancelCrossPathBranch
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

theorem unique (one : selected ma rec old i) {j : Nat} (two : selected ma rec old j) :
    i = j := Option.some.inj (one.2.1.symm.trans two.2.1)

variable (h : Input s x m k r p q actor ma rec old)
include h

theorem direct (hit : selected ma rec old i)
    (free : needs corrected ma actor old 0 height.toNat now.toBitVec.toInt = false) :
    run corrected x m k r p q height now revision n check s =
      commit m r (slot m i) p q revision (word ma 91)
        (due old 0 height.toNat now.toBitVec.toInt) (n == 0) s := by
  rw [CancelCrossPath.run,enter h hit,free]
  rfl

theorem keeper (hit : selected ma rec old i)
    (need : needs corrected ma actor old 0 height.toNat now.toBitVec.toInt = true) :
    run corrected x m k r p q height now revision n check s =
      (check (word ma 91) >>= fun done =>
        commit m r (slot m i) p q revision (word ma 91) false done) s := by
  have live : due old 0 height.toNat now.toBitVec.toInt = false :=
    Bool.not_eq_true _ |>.mp (by
      intro expired
      simp [needs,expired] at need)
  rw [CancelCrossPath.run,enter h hit,need,live]
  rfl

theorem reached (ok : run corrected x m k r p q height now revision n check s = .ok () u) :
    ∃ i, selected ma rec old i := by
  apply Classical.byContradiction
  intro no
  rw [CancelCrossPath.run,missing h no] at ok
  contradiction

theorem directIff (free : needs corrected ma actor old 0 height.toNat now.toBitVec.toInt = false) :
    (∃ u, run corrected x m k r p q height now revision n check s = .ok () u) ↔
      ∃ i, selected ma rec old i ∧ eligible ma rec old i revision (n == 0) := by
  constructor
  · rintro ⟨u,ok⟩
    obtain ⟨i,hit⟩ := reached h ok
    rw [direct h hit free] at ok
    exact ⟨i,hit,(CancelCrossReleaseRule.admitted (h.post hit.2.1)).mp ⟨u,ok⟩⟩
  · rintro ⟨i,hit,yes⟩
    simp only [direct h hit free]
    exact (CancelCrossReleaseRule.admitted (h.post hit.2.1)).mpr yes

end Program.CancelCrossPathBranch
