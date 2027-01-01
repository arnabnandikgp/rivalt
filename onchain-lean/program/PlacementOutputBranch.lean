import PlacementOutputPath

namespace Program.PlacementOutputBranch
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail rest)
open PlacementChosen (Chosen)
open PlacementPositionRule (address Named)
open PlacementPackedCheck (Allowed step)
open PlacementPositionRoute (page)
open PlacementBranchStart (buffer)
open PlacementContext (base state)
open PlacementContextData (spent Inputs)
open MakerClock (ptr stamp)
open PlacementBankClock (Read)
open PlacementBankOrder (branch)
open PlacementSiteGate (Admissible Prepared)
open PlacementRequestTerms (Valid)
open PlacementRequestRoute (prepare post)
open PlacementOutputDecision (Granted Completed)
variable {s t u v w y z : SvmState} {p len height mask i retained : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {ip : Raw} {k : Key} {b : UInt8} {rt : StartRule.Runtime}

open PlacementOutputPath (Located)

/-- Conditions read from the original bank and the specified services. -/
def Checks (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (mask i : Ptr) (ip : Raw) (retained : Ptr) :=
  Allowed e (rows s p xs).ma (BankWire.message s p xs len) (rest s p xs) mask ∧
  Chosen s p xs e i ip ∧ Named e (rows s p xs).ma ip ∧
  Admissible e (rows s p xs) ip (rest s p xs) ∧
  Valid e (BankWire.message s p xs len) (rows s p xs) ip retained ∧
  Granted s p len xs e ip retained

def Accept (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env) :=
  ∃ mask i ip retained, Checks s p len xs e mask i ip retained

def Receipt (s t u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) :=
  ∃ mask i ip retained v w z k b y,
    Checks s p len xs e mask i ip retained ∧
    Located s t v w z p len xs e mask i k b ∧
    prepare p len xs i (base z) (state z p len xs mask i) = .ok () y ∧
    Prepared s (state z p len xs mask i) y p len xs e ip i mask (base z) ∧
    Completed s y u p len xs (base z) i e ip retained

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (room : 2720 ≤ s.stackSp.toNat) (rd : Read s t e)
    (svc : PlacementContextGate.Services s t p len xs e)
    (calls : PlacementPostingEntry.Services s t p len xs e) (service : rt.find = e.derive)
include h ready tail room rd svc calls service

theorem receipt (run : branch p len xs true (ptr t) (stamp t) = .ok () u) :
    Receipt s t u p len xs e := by
  obtain ⟨mask,allow,pass⟩ :=
    (PlacementPostingEntry.accepted h ready tail (by omega) service rd svc calls).mp run
  obtain ⟨v,op⟩ := PlacementOutputPath.witness h ready tail room rd svc allow
  obtain ⟨i,ip,chosen,name,valid⟩ := pass v op
  obtain ⟨w,addr,fr⟩ := PlacementOutputPath.named h ready tail room rd svc op chosen name
  obtain ⟨k,b,answer,found⟩ := valid w addr
  obtain ⟨z,hit⟩ := PlacementOutputPath.found h ready tail room rd svc allow chosen op addr fr answer
  obtain ⟨facts,admissible,retained,ok,finish⟩ := found z hit.2.2.1
  have agree := calls i ip chosen z mask k b facts
  obtain ⟨y,pre⟩ := (PlacementSiteGate.decision h ready tail (by omega) chosen facts agree).mpr admissible
  obtain ⟨prepared,postOk⟩ := finish y pre
  obtain ⟨granted,completed⟩ :=
    PlacementOutputDecision.accepted h ready tail chosen facts room allow admissible pre prepared ok postOk
  exact ⟨mask,i,ip,retained,v,w,z,k,b,y,⟨allow,chosen,name,admissible,ok,granted⟩,hit,pre,prepared,completed⟩

theorem decision :
    (∃ u, branch p len xs true (ptr t) (stamp t) = .ok () u) ↔ Accept s p len xs e := by
  constructor
  · rintro ⟨u,run⟩
    obtain ⟨mask,i,ip,retained,_,_,_,_,_,_,checks,_⟩ := receipt h ready tail room rd svc calls service run
    exact ⟨mask,i,ip,retained,checks⟩
  · rintro ⟨mask,i,ip,retained,allow,chosen,name,admissible,ok,granted⟩
    have answer : e.derive (PackedRule.pageSeeds (rows s p xs).ma ip (byte (rows s p xs).order 106)) =
        some ((rows s p xs).order.account.key,byte (rows s p xs).order 9) := ok.2.1.2.2.2.2.2
    obtain ⟨v,w,z,op,addr,find,facts⟩ :=
      PlacementOutputPath.path h ready tail room rd svc allow chosen name answer
    have agree := calls i ip chosen z mask _ _ facts
    obtain ⟨y,pre⟩ := (PlacementSiteGate.decision h ready tail (by omega) chosen facts agree).mpr admissible
    have prepared := (PlacementSiteGate.accepted h ready tail (by omega) chosen facts agree pre).2
    obtain ⟨u,postOk⟩ :=
      (PlacementOutputDecision.decision h ready tail chosen facts room allow admissible pre prepared ok).mpr granted
    refine ⟨u,(PlacementPostingEntry.accepted h ready tail (by omega) service rd svc calls).mpr
      ⟨mask,allow,?_⟩⟩
    intro v' op'
    rw [op] at op'
    cases op'
    refine ⟨i,ip,chosen,name,?_⟩
    intro w' addr'
    rw [addr] at addr'
    cases addr'
    refine ⟨_,_,answer,?_⟩
    intro z' find'
    rw [find] at find'
    cases find'
    refine ⟨facts,admissible,retained,ok,?_⟩
    intro y' pre'
    rw [pre] at pre'
    cases pre'
    exact ⟨prepared,postOk⟩

end Program.PlacementOutputBranch
