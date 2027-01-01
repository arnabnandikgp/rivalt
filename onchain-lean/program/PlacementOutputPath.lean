import PlacementOutputDecision

namespace Program.PlacementOutputPath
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

def Located (s t v w z : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (mask i : Ptr) (k : Key) (b : UInt8) :=
  step s (stamp t) p xs len = .ok mask v ∧
  address p len xs i v = .ok () w ∧
  page p len xs (buffer (stamp t)) i w = .ok b z ∧
  Inputs s t z (state z p len xs mask i) p len xs e mask i k b

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (room : 2720 ≤ s.stackSp.toNat) (rd : Read s t e)
    (svc : PlacementContextGate.Services s t p len xs e)
    (allow : Allowed e (rows s p xs).ma (BankWire.message s p xs len) (rest s p xs) mask)
include h ready tail room rd svc allow

theorem witness : ∃ v, step s (stamp t) p xs len = .ok mask v :=
  (PlacementPackedDecision.decision h ready rd.frame (by omega) tail svc.legacy).1.mpr allow

omit allow in
theorem named (op : step s (stamp t) p xs len = .ok mask v)
    (chosen : Chosen s p xs e i ip) (name : Named e (rows s p xs).ma ip) :
    ∃ w, address p len xs i v = .ok () w ∧ Frame v w 112 := by
  have fr := (PlacementPackedDecision.decision h ready rd.frame (by omega) tail svc.legacy).2 v op
  have endAt := rd.frame.level
  have level := (PlacementBufferFrame.keep h ready rd.frame (by omega) tail op).1.level
  have top := (PlacementContextData.bounds (BankWire.message s p xs len)).2
  unfold spent at top
  have check := PlacementPositionRule.checked h ready tail fr chosen (by omega)
    (svc.position mask v op i ip chosen)
  obtain ⟨w,hit⟩ := check.iff.mpr name
  exact ⟨w,hit,check.frame w hit⟩

theorem found (chosen : Chosen s p xs e i ip)
    (op : step s (stamp t) p xs len = .ok mask v)
    (addr : address p len xs i v = .ok () w) (fr : Frame v w 112)
    (answer : e.derive (PackedRule.pageSeeds (rows s p xs).ma ip (byte (rows s p xs).order 106)) =
      some (k,b)) : ∃ z, Located s t v w z p len xs e mask i k b := by
  have first := rd.frame.level
  have small := (PlacementBufferFrame.keep h ready rd.frame (by omega) tail op).1
  have join := compose small fr
  have top := join.level
  have cap := (PlacementContextData.bounds (BankWire.message s p xs len)).2
  unfold spent at cap
  have call := svc.order mask v op i ip chosen w addr
  unfold PlacementPagePass.Service at call
  rw [answer] at call
  unfold PlacementPagePass.answer at call
  have fit : (buffer (stamp t)).toNat+40 = (stamp t).stackSp.toNat :=
    (PlacementBranchStart.frame (by omega : 40 ≤ (stamp t).stackSp.toNat)).level
  obtain ⟨z,result,key,bump,keep⟩ := PlacementPageFind.returned join (by omega) (by omega) call
  exact ⟨z,op,addr,result,PlacementContextData.inputs h ready tail (by omega) rd allow chosen keep key bump⟩

theorem path (chosen : Chosen s p xs e i ip) (name : Named e (rows s p xs).ma ip)
    (answer : e.derive (PackedRule.pageSeeds (rows s p xs).ma ip (byte (rows s p xs).order 106)) =
      some (k,b)) : ∃ v w z, Located s t v w z p len xs e mask i k b := by
  obtain ⟨v,op⟩ := witness h ready tail room rd svc allow
  obtain ⟨w,addr,fr⟩ := named h ready tail room rd svc op chosen name
  obtain ⟨z,done⟩ := found h ready tail room rd svc allow chosen op addr fr answer
  exact ⟨v,w,z,done⟩

end Program.PlacementOutputPath
