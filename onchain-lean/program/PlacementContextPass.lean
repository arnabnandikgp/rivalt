import PlacementContextGate

namespace Program.PlacementContextPass
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBranchStart (endArgs buffer prepared)
open PlacementBankTail (rest count)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {k : Key} {b : UInt8} {used : Nat} {mask : Ptr}
open PlacementBankTail (Tail)
open PlacementBankWitness (index)
variable {ip : Raw} {i clock : Ptr}
open PlacementChosen (cursor Chosen)
open PlacementPositionRule (address Named)
open PlacementPackedEntry (next)
variable {w z : SvmState} {gen : Ptr}

open PlacementPackedCheck (Allowed step)
open PlacementPositionRoute (start request page)
open PlacementContext (base state)
open PlacementContextData (spent Inputs)
open PlacementBufferFrame (depth)
open MakerClock (ptr stamp)
open PlacementBankClock (Read)
open PlacementBankOrder (branch)

open PlacementContextGate (Services AtRequest reached)

def Routed (s t u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env) :=
  ∃ mask, Allowed e (rows s p xs).ma (BankWire.message s p xs len) (rest s p xs) mask ∧
    ∀ v, step s (stamp t) p xs len = .ok mask v →
      ∃ i ip, Chosen s p xs e i ip ∧ Named e (rows s p xs).ma ip ∧
        ∀ w, address p len xs i v = .ok () w → AtRequest s t u p len xs e mask i ip w

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (room : 1504 ≤ s.stackSp.toNat) (rd : Read s t e) (svc : Services s t p len xs e)
include h ready tail room rd svc

/-- From the packed branch after the clock to the actual checked request
and posting continuation. The position and page services only have to agree
at the calls that are reached. -/
theorem accepted : branch p len xs true (ptr t) (stamp t) = .ok () u ↔ Routed s t u p len xs e := by
  have first := rd.frame.level
  have space : 888 ≤ s.stackSp.toNat := by omega
  have free {v : SvmState} {mask : Ptr} (op : step s (stamp t) p xs len = .ok mask v) :
      112 ≤ v.stackSp.toNat := by
    have eq := (PlacementBufferFrame.keep h ready rd.frame space tail op).1.level
    have bound := (PlacementContextData.bounds (BankWire.message s p xs len)).2
    unfold spent at bound
    omega
  rw [PlacementPackedPass.accepted h ready rd.frame space tail svc.legacy]
  constructor
  · rintro ⟨mask,allow,pass⟩
    refine ⟨mask,allow,?_⟩
    intro v op
    obtain ⟨fr,run⟩ := pass v op
    obtain ⟨i,ip,chosen,named,valid⟩ :=
      (PlacementPositionPass.accepted h ready tail fr (free op) (svc.position mask v op)).mp run
    refine ⟨i,ip,chosen,named,?_⟩
    intro w ok
    obtain ⟨keep,last⟩ := valid w ok
    exact (reached h ready tail room rd svc allow op chosen ok keep).mp last
  · rintro ⟨mask,allow,pass⟩
    refine ⟨mask,allow,?_⟩
    intro v op
    have fr := (PlacementPackedDecision.decision h ready rd.frame space tail svc.legacy).2 _ op
    have pos := svc.position mask v op
    refine ⟨fr,(PlacementPositionPass.accepted h ready tail fr (free op) pos).mpr ?_⟩
    obtain ⟨i,ip,chosen,named,valid⟩ := pass v op
    refine ⟨i,ip,chosen,named,?_⟩
    intro w ok
    have keep := (PlacementPositionRule.checked h ready tail fr chosen (free op) (pos i ip chosen)).frame w ok
    exact ⟨keep,(reached h ready tail room rd svc allow op chosen ok keep).mpr (valid w ok)⟩

end Program.PlacementContextPass
