import PlacementSiteBank

namespace Program.PlacementSiteGate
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

open PlacementSiteRuntime (Bank)
open PlacementSitePass (Rule Outcome Calls)
open PlacementTickEntry (Aligned)
open PlacementRequestRoute (prepare)
open CollectTable (input)
variable {older : List Key}

open PlacementSiteBank (origin)

def Service (s u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (ip : Raw) (i ctx : Ptr) :=
  let x := slots p xs len
  let y := rows s p xs
  Aligned y.exec y.layout → Portfolio.validLeg (Venue.Release.leg ip) = true →
    ∀ w, inspect (position p xs i) u = .ok () w →
      Calls w ctx (position p xs i) (dataPtr x.exec) (dataPtr x.layout) e ip y.exec y.layout

def Admissible (e : Governance.Env) (y : PlacementBank.Rows) (ip : Raw) (extra : List Raw) :=
  Aligned y.exec y.layout ∧ Portfolio.validLeg (Venue.Release.leg ip) = true ∧
    Rule e ip y.exec y.layout extra

def Prepared (s u v : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (ip : Raw) (i mask ctx : Ptr) :=
  let y := rows s p xs
  ∃ w older, inspect (position p xs i) u = .ok () w ∧
    Frame u w (spent u (position p xs i)) ∧ CollectMask.Tracked mask (rest s p xs) older ∧
    Known (rest s p xs) older ∧ origin s p len xs i w ctx e ip older ∧
    Outcome s w v p xs ctx e ip y.exec y.layout (key y.exec 10 :: older)

variable (h : PlacementRawEntry.Runtime s p xs len e) (ready : Ready s p xs len height e true)
    (tail : Tail xs keys) (room : 1888 ≤ s.stackSp.toNat)
    (chosen : Chosen s p xs e i ip) (facts : Inputs s t z u p len xs e mask i k b)
    (svc : Service s u p len xs e ip i (base z))
include h ready tail room chosen facts svc

theorem accepted (op : prepare p len xs i (base z) u = .ok () v) :
    Admissible e (rows s p xs) ip (rest s p xs) ∧
    Prepared s u v p len xs e ip i mask (base z) := by
  obtain ⟨aligned,valid,step⟩ := (PlacementTickPass.decision h ready tail chosen facts (by omega)).mp op
  obtain ⟨w,read⟩ := (PlacementTickPass.valid h ready tail chosen facts (by omega)).iff.mpr valid
  obtain ⟨frame,pass⟩ := step w read
  obtain ⟨older,used,known,bank⟩ :=
    PlacementSiteBank.bank h ready tail chosen facts room aligned valid frame
  obtain ⟨rule,post⟩ := PlacementSitePass.accepted bank tail (svc aligned valid w read) pass
  exact ⟨⟨aligned,valid,rule⟩,w,older,read,frame,used,known,bank,post⟩

theorem decision :
    (∃ v, prepare p len xs i (base z) u = .ok () v) ↔
      Admissible e (rows s p xs) ip (rest s p xs) := by
  constructor
  · rintro ⟨v,op⟩
    exact (accepted h ready tail room chosen facts svc op).1
  · rintro ⟨aligned,valid,rule⟩
    have spec := PlacementTickPass.valid h ready tail chosen facts (by omega)
    obtain ⟨w,read⟩ := spec.iff.mpr valid
    have frame := spec.frame _ read
    obtain ⟨_,_,_,bank⟩ := PlacementSiteBank.bank h ready tail chosen facts room aligned valid frame
    obtain ⟨v,pass⟩ := (PlacementSitePass.decision bank tail (svc aligned valid w read)).mpr rule
    refine ⟨v,(PlacementTickPass.decision h ready tail chosen facts (by omega)).mpr
      ⟨aligned,valid,?_⟩⟩
    intro y ok
    rw [read] at ok
    cases ok
    exact ⟨frame,pass⟩

end Program.PlacementSiteGate
