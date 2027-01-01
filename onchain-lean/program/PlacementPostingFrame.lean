import PlacementPostingEntry

namespace Program.PlacementPostingFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail)
open PlacementChosen (cursor Chosen)
open PlacementBranchStart (buffer)
open PlacementContextData (Inputs)
open MakerClock (ptr stamp)
variable {s t u v z : SvmState} {p len height mask i : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {rt : StartRule.Runtime} {keys : Nat → Key} {k : Key} {b : UInt8}
    {ip : Raw} {used : Nat}

open PlacementPositionRoute (request)
open PlacementBankTail (count)
open PlacementBranchStart (endArgs)
open PlacementContext (base state)
open CollectSequence (bind)
variable {ctx slot now prior : Ptr}

open PlacementBankTail (rest)
open PlacementTickPass (position tick)
open LaneCashLeg (inspect spent)
open PlacementContextView (Known)
open PlacementRequestPass (Stable)
variable {w : SvmState}

open PlacementSiteGate (Prepared)
open PlacementRequestRoute (prepare post)
open PlacementRequestTerms (Valid)
open PlacementMemberDecision (kind)

/-- Exact persistent scratch below the context after building the member
and, for a live position, locating the old tick. -/
def depth (ip : Raw) : Nat := if kind ip = 1 then 336 else 0

theorem level {a r l : Ptr} {extra : List Raw} {older : List Key}
    (data : PlacementSite.Data w ctx a r l ip (rows s p xs).exec (rows s p xs).layout)
    (view : CollectView.View w ctx extra older) (space : 336 ≤ w.stackSp.toNat)
    (step : Tick.before ctx r a l w = .ok () v) :
    v.stackSp.toNat + depth ip = w.stackSp.toNat := by
  have top := data.limit
  have high := data.high
  have size := data.recSize
  have fit := data.record.fits
  obtain ⟨_,y,_,built,_,out⟩ :=
    PlacementBefore.success data.src (by omega) (by omega) view top space step
  have first := (PlacementBefore.frame built top).level
  unfold PlacementBefore.cost at first
  unfold depth
  by_cases live : kind ip = 1
  · rw [ite_eq_left live] at out first ⊢
    obtain ⟨_,_,_,hit⟩ := out
    have := hit.level
    omega
  · rw [ite_eq_right live] at out first ⊢
    rw [out.1]
    exact first

theorem preserved (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (chosen : Chosen s p xs e i ip) (facts : Inputs s t z u p len xs e mask i k b)
    (room : 1888 ≤ s.stackSp.toNat)
    (op : prepare p len xs i (base z) u = .ok () v)
    (receipt : Prepared s u v p len xs e ip i mask (base z)) :
    ∃ n, n ≤ 1888 ∧ Frame s v n := by
  obtain ⟨w,older,read,fr,_,_,bank,below,_⟩ := receipt
  obtain ⟨_,_,run⟩ := (PlacementTickPass.decision h ready tail chosen facts (by omega)).mp op
  have step := (run w read).2
  have exactDepth := level bank.data bank.view bank.room step
  have max : depth ip ≤ 336 := by unfold depth;split <;> decide
  have leg : spent u (position p xs i) ≤ 48 := by
    unfold spent CollectPosition.used
    split <;> decide
  have cost := (PlacementContextData.bounds (BankWire.message s p xs len)).2
  have first := compose facts.frame fr
  have lev := first.level
  have sep := bank.below
  refine ⟨792 + PlacementContextData.spent (BankWire.message s p xs len) + 424 +
    spent u (position p xs i) + depth ip,by omega,by omega,?_,below.quiet.trans first.trace⟩
  exact fun j ge => (below.keep j (by omega)).trans (first.keep j ge)

end Program.PlacementPostingFrame
