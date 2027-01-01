import CancelCrossPathBranch
import GovernInput

namespace Program.CancelCrossPathCheck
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

/-- Interface to the keeper path only. None denotes refusal. Returning
false means the health check passed with unused accounts. Their late
refusal takes place after the slot and aggregate writes. -/
structure Check (s : SvmState) (ma : Raw) (check : Ptr → SolanaM Bool)
    (answer : Option Bool) : Prop where
  matchesRule : ∀ done, (∃ t, check (word ma 91) s = .ok done t) ↔ answer = some done
  space : ∀ done t, check (word ma 91) s = .ok done t →
    (∃ used, Frame s t used) ∧ 232 ≤ t.stackSp.toNat

theorem preserved (src : CancelCrossPostInput.Input s m r i ma rec p q old)
    {used : Nat} (step : Frame s t used) (room : 232 ≤ t.stackSp.toNat) :
    CancelCrossPostInput.Input t m r i ma rec p q old := by
  have low := src.above
  have apart := src.cross.apart
  have level := step.level
  exact ⟨⟨keepInput src.cross.margin low (below step),
    keepInput src.cross.record (by omega) (below step),src.cross.size,src.cross.width,
    src.cross.active,src.cross.cap,apart⟩,keepInput src.row src.high (below step),
    src.length,src.codec,src.apart,room,by omega,src.offset⟩

variable (h : Input s x m k r p q actor ma rec old)
include h

theorem keeperIff (need : needs corrected ma actor old 0 height.toNat now.toBitVec.toInt = true)
    (review : Check s ma check answer) :
    (∃ u, run corrected x m k r p q height now revision n check s = .ok () u) ↔
      ∃ i done, selected ma rec old i ∧ answer = some done ∧ eligible ma rec old i revision done := by
  constructor
  · rintro ⟨u,ok⟩
    obtain ⟨i,hit⟩ := reached h ok
    rw [keeper h hit need] at ok
    obtain ⟨done,t,prior,post⟩ := (bind_ok_iff ..).mp ok
    obtain ⟨⟨_,step⟩,room⟩ := review.space _ _ prior
    have src := preserved (h.post hit.2.1) step room
    exact ⟨i,done,hit,(review.matchesRule done).mp ⟨t,prior⟩,
      (CancelCrossReleaseRule.admitted src).mp ⟨u,post⟩⟩
  · rintro ⟨i,done,hit,eq,yes⟩
    obtain ⟨t,prior⟩ := (review.matchesRule done).mpr eq
    obtain ⟨⟨_,step⟩,room⟩ := review.space _ _ prior
    have src := preserved (h.post hit.2.1) step room
    obtain ⟨u,post⟩ := (CancelCrossReleaseRule.admitted (expired:=false) src).mpr yes
    exact ⟨u,by rw [keeper h hit need,bind prior];exact post⟩

end Program.CancelCrossPathCheck
