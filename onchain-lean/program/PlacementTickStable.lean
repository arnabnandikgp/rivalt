import PlacementBefore

namespace Program.PlacementTickStable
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

open PlacementTickWindow (Below Window)

variable (h : PlacementRawEntry.Runtime s p xs len e) (ready : Ready s p xs len height e true)
    (tail : Tail xs keys)
include h ready tail

theorem effect (chosen : Chosen s p xs e i ip) (valid : Portfolio.validLeg (Venue.Release.leg ip) = true)
    (win : Window s w p len xs ctx i mask ip) (room : 336 ≤ w.stackSp.toNat)
    (step : tick p len xs i ctx w = .ok () v) : Below w v ctx := by
  have fixed := PlacementBankInput.images (PlacementRawEntry.input h ready.1)
  have start : Frame s s 0 := ⟨rfl,fun _ _ => rfl,rfl⟩
  have initial := (PlacementChosen.located h ready tail start chosen).2
  have src : PlacementMemberSource.Source w ctx (position p xs i) ip :=
    ⟨win.selected.bytes,chosen.2.2.2.2.2.1,valid,by omega,win.low,Nat.le_trans win.high initial.above⟩
  have fits := win.record.bytes.fits
  have size := fixed.execSize
  have cap : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  obtain ⟨_,_,_,view⟩ := win.marked
  have endRec : (dataPtr (slots p xs len).exec).toNat+124 ≤ 2^64 := by
    rw [size] at fits
    exact fits
  obtain ⟨_,_,_,_,below,_⟩ := PlacementBefore.success src
    (Nat.le_trans win.high fixed.exec.above) endRec view (Nat.le_trans win.high cap) room step
  exact below

variable (room : 1888 ≤ s.stackSp.toNat)
include room

theorem stable : Stable s t p len xs e := by
  intro i ip chosen z mask k b facts
  apply PlacementTickPass.retains h ready tail chosen facts (by omega)
  intro _ leg w _ fr v ok
  have win := PlacementTickWindow.window h ready tail chosen facts (by omega) fr
  have cap := (PlacementContextData.bounds (BankWire.message s p xs len)).2
  have first := facts.frame.level
  have next := fr.level
  have cost : spent (state z p len xs mask i) (position p xs i) ≤ 48 := by
    unfold spent CollectPosition.used
    split <;> decide
  have post := effect h ready tail chosen leg win (by omega) ok
  have before := compose facts.frame fr
  have bound := win.high
  have lower := post.stack
  exact ⟨s.stackSp.toNat-v.stackSp.toNat,by omega,
    fun j ge => (post.keep j (by omega)).trans (before.keep j ge),post.quiet.trans before.trace⟩

/-- The request now uses the actual tick writes. No frame or lookup
result for the tick page is assumed. Posting remains an explicit call. -/
theorem accepted (service : rt.find = e.derive) (rd : PlacementBankClock.Read s t e)
    (svc : PlacementContextGate.Services s t p len xs e) :
    PlacementBankOrder.branch p len xs true (ptr t) (stamp t) = .ok () u ↔
      PlacementRequestPass.Passed s t u p len xs e :=
  PlacementRequestPass.accepted h ready tail (stable h ready tail room) service (by omega) rd svc

end Program.PlacementTickStable
