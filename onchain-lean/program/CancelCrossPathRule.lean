import CancelCrossPathCheck

namespace Program.CancelCrossPathRule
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

def Accept (corrected : Bool) (actor : Key) (ma rec old : Raw) (height now revision n : Ptr)
    (answer : Option Bool) :=
  (if needs corrected ma actor old 0 height.toNat now.toBitVec.toInt then
    answer = some true else n = 0) ∧
  ∃ i, selected ma rec old i ∧ eligible ma rec old i revision true

theorem covered (yes : eligible ma rec old i revision done) : done = true :=
  yes.2.2.1

variable (h : Input s x m k r p q actor ma rec old)
include h

variable (review : needs corrected ma actor old 0 height.toNat now.toBitVec.toInt = true →
  Check s ma check answer)
include review

theorem decision :
    (∃ u, run corrected x m k r p q height now revision n check s = .ok () u) ↔
      Accept corrected actor ma rec old height now revision n answer := by
  unfold Accept
  cases branch : needs corrected ma actor old 0 height.toNat now.toBitVec.toInt with
  | false =>
    rw [CancelCrossPathBranch.directIff h branch,ite_eq_right (by decide)]
    constructor
    · rintro ⟨i,hit,yes⟩
      have eq : n = 0 := beq_iff_eq.mp (covered yes)
      rw [covered yes] at yes
      exact ⟨eq,i,hit,yes⟩
    · rintro ⟨rfl,i,hit,yes⟩
      exact ⟨i,hit,yes⟩
  | true =>
    rw [keeperIff h branch (review branch),ite_eq_left rfl]
    constructor
    · rintro ⟨i,done,hit,eq,yes⟩
      obtain rfl := covered yes
      exact ⟨eq,i,hit,yes⟩
    · rintro ⟨eq,i,hit,yes⟩
      exact ⟨i,true,hit,eq,yes⟩

theorem refused :
    (∃ code u, run corrected x m k r p q height now revision n check s = .err code u ∧
      OwnerReceipt.visible s (run corrected x m k r p q height now revision n check s) = s) ↔
      ¬ Accept corrected actor ma rec old height now revision n answer := by
  rw [← decision h review]
  constructor
  · rintro ⟨c,u,err,_⟩ ⟨v,ok⟩
    rw [err] at ok
    contradiction
  · intro no
    cases e : run corrected x m k r p q height now revision n check s with
    | ok val v => cases val; exact False.elim (no ⟨v,e⟩)
    | err c u => exact ⟨c,u,rfl,rfl⟩

end Program.CancelCrossPathRule
