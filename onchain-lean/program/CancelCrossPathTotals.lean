import CancelCrossPathReceipt

namespace Program.CancelCrossPathTotals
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

open CancelCrossInput (orders reserved)
open RestingBalance (held)
open CancelCrossPathReceipt (result)
open CancelCrossPathBranch (unique)

/-- Both lists exclude this order. The first lists other orders on
the same market. Zero-valued siblings still count as live orders. -/
def Consistent (ma old : Raw) (i : Nat) (same other : List Nat) :=
  reserved ma i = same.sum + held old (terms old) ∧
  orders ma i = same.length+1 ∧
  (word ma 91).toNat = reserved ma i + other.sum

variable (h : Input s x m k r p q actor ma rec old)
include h
variable (review : needs corrected ma actor old 0 height.toNat now.toBitVec.toInt = true →
  Check s ma check answer)
include review
variable (ok : run corrected x m k r p q height now revision n check s = .ok () u)
include ok

theorem reconcile (hit : selected ma rec old i) (same other : List Nat)
    (initial : Consistent ma old i same other) :
    (u.readU64 (slot m i+84)).toNat = same.sum ∧
    (u.readU32 (slot m i+92)).toNat = same.length ∧
    (u.readU64 (m+91)).toNat = same.sum + other.sum := by
  obtain ⟨_,j,_,_,found,_,_,readback,amount,total,_⟩ := result h review ok
  have eq : i = j := unique hit found
  subst j
  obtain ⟨before,count,aggregate⟩ := initial
  have paid := readback.released
  have size := readback.count
  exact ⟨by omega,by omega,by omega⟩

theorem visible :
    traceOf u = traceOf (OwnerTriple.logged s
      [RestingPayload.payload (CancelFinal.after old revision
        (due old 0 height.toNat now.toBitVec.toInt) false).data (terms old) (left ma old)]) ∧
    CancelFunds.active q u = .err 6025 u ∧
    ∀ z : Ptr, s.stackSp.toNat ≤ z.toNat → CancelCrossFrame.Outside m r i z →
      CancelCrossPostRow.Outside q z → selected ma rec old i → u.mem z = s.mem z := by
  obtain ⟨_,j,_,_,found,step,receipt,_⟩ := result h review ok
  refine ⟨receipt.trace.trans (OwnerEmit.loggedTrace _ step.trace),receipt.terminal,?_⟩
  intro z high away outside hit
  have eq : i = j := unique hit found
  subst j
  have lvl := step.level
  exact (receipt.keep _ (by omega) away outside).trans (step.keep _ high)

end Program.CancelCrossPathTotals
