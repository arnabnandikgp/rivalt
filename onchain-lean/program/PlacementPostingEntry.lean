import PlacementSiteGate

namespace Program.PlacementPostingEntry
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

open PlacementSiteGate (Service Admissible Prepared)
open PlacementPositionRoute (page)
open PlacementRequestTerms (Valid)
open PlacementRequestRoute (post)
open PlacementPackedCheck (Allowed step)
open PlacementPositionRule (Named address)

def Services (s t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env) :=
  ∀ i ip, Chosen s p xs e i ip → ∀ z mask k b,
    Inputs s t z (state z p len xs mask i) p len xs e mask i k b →
    Service s (state z p len xs mask i) p len xs e ip i (base z)

def Enter (s u v : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (mask i : Ptr) (ip : Raw) (z : SvmState) :=
  Admissible e (rows s p xs) ip (rest s p xs) ∧
    ∃ prior, Valid e (BankWire.message s p xs len) (rows s p xs) ip prior ∧
      ∀ w, prepare p len xs i (base z) u = .ok () w →
        Prepared s u w p len xs e ip i mask (base z) ∧ post s p len xs mask i (base z) prior w = .ok () v

def Passed (s t u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env) :=
  ∃ mask, Allowed e (rows s p xs).ma (BankWire.message s p xs len) (rest s p xs) mask ∧
    ∀ v, step s (stamp t) p xs len = .ok mask v →
      ∃ i ip, Chosen s p xs e i ip ∧ Named e (rows s p xs).ma ip ∧
        ∀ w, address p len xs i v = .ok () w →
          ∃ k b, e.derive (PackedRule.pageSeeds (rows s p xs).ma ip (byte (rows s p xs).order 106)) =
              some (k,b) ∧
            ∀ z, page p len xs (buffer (stamp t)) i w = .ok b z →
              Inputs s t z (state z p len xs mask i) p len xs e mask i k b ∧
              Enter s (state z p len xs mask i) u p len xs e mask i ip z

variable (h : PlacementRawEntry.Runtime s p xs len e) (ready : Ready s p xs len height e true)
    (tail : Tail xs keys) (room : 1888 ≤ s.stackSp.toNat)
include h ready tail room

theorem enter (chosen : Chosen s p xs e i ip) (facts : Inputs s t z u p len xs e mask i k b)
    (svc : Service s u p len xs e ip i (base z)) :
    PlacementRequestPass.Posting s u v p len xs e mask i ip z ↔ Enter s u v p len xs e mask i ip z := by
  constructor
  · rintro ⟨prior,w,valid,step,run⟩
    obtain ⟨allowed,prepared⟩ := PlacementSiteGate.accepted h ready tail room chosen facts svc step
    refine ⟨allowed,prior,valid,?_⟩
    intro y ok
    rw [step] at ok
    cases ok
    exact ⟨prepared,run⟩
  · rintro ⟨allowed,prior,valid,continueAt⟩
    obtain ⟨w,op⟩ := (PlacementSiteGate.decision h ready tail room chosen facts svc).mpr allowed
    exact ⟨prior,w,valid,op,(continueAt w op).2⟩

theorem accepted (service : rt.find = e.derive) (rd : PlacementBankClock.Read s t e)
    (svc : PlacementContextGate.Services s t p len xs e) (calls : Services s t p len xs e) :
    PlacementBankOrder.branch p len xs true (ptr t) (stamp t) = .ok () u ↔
      Passed s t u p len xs e := by
  rw [PlacementTickStable.accepted h ready tail room service rd svc]
  unfold PlacementRequestPass.Passed Passed
  apply exists_congr
  intro mask
  apply and_congr_right
  intro _
  apply forall_congr'
  intro v
  apply forall_congr'
  intro _
  apply exists_congr
  intro i
  apply exists_congr
  intro ip
  apply and_congr_right
  intro chosen
  apply and_congr_right
  intro _
  apply forall_congr'
  intro w
  apply forall_congr'
  intro _
  unfold PlacementRequestPass.Checked
  apply exists_congr
  intro k
  apply exists_congr
  intro b
  apply and_congr_right
  intro _
  apply forall_congr'
  intro z
  apply forall_congr'
  intro _
  apply and_congr_right
  intro facts
  exact enter h ready tail room chosen facts (calls i ip chosen z mask k b facts)

end Program.PlacementPostingEntry
