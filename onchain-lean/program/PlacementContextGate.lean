import PlacementContextData

namespace Program.PlacementContextGate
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

/-- Restrict the derivation assumptions to calls reached by admission. -/
structure Services (s t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) : Prop where
  legacy : PlacementPackedTrailer.Service s (stamp t) p xs len e
  position : ∀ mask v, step s (stamp t) p xs len = .ok mask v →
    ∀ i ip, Chosen s p xs e i ip → PlacementPositionRule.Service v p len xs i e (rows s p xs).ma ip
  order : ∀ mask v, step s (stamp t) p xs len = .ok mask v →
    ∀ i ip, Chosen s p xs e i ip → ∀ w, address p len xs i v = .ok () w →
      PlacementPagePass.Service (stamp t) w p len xs i e (rows s p xs).ma ip (rows s p xs).order

def AtRequest (s t u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (mask i : Ptr) (ip : Raw) (w : SvmState) :=
  ∃ k b, e.derive (PackedRule.pageSeeds (rows s p xs).ma ip (byte (rows s p xs).order 106)) =
      some (k,b) ∧
    ∀ z, page p len xs (buffer (stamp t)) i w = .ok b z →
      Inputs s t z (state z p len xs mask i) p len xs e mask i k b ∧
      request s (stamp t) p len (ptr t) xs mask i (base z) b (state z p len xs mask i) = .ok () u

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (room : 1504 ≤ s.stackSp.toNat) (rd : Read s t e) (svc : Services s t p len xs e)
    (allow : Allowed e (rows s p xs).ma (BankWire.message s p xs len) (rest s p xs) mask)
    (op : step s (stamp t) p xs len = .ok mask v)
include h ready tail room rd svc allow op

theorem reached (chosen : Chosen s p xs e i ip) (ok : address p len xs i v = .ok () w)
    (fr : Frame v w 112) :
    start s (stamp t) p len (ptr t) xs mask i w = .ok () u ↔ AtRequest s t u p len xs e mask i ip w := by
  have first := rd.frame.level
  have small := (PlacementBufferFrame.keep h ready rd.frame (by omega) tail op).1
  have join := compose small fr
  have top := join.level
  have cap := (PlacementContextData.bounds (BankWire.message s p xs len)).2
  unfold spent at cap
  rw [PlacementPagePass.accepted join (by omega) (by omega) (svc.order mask v op i ip chosen w ok)]
  constructor
  · rintro ⟨k,b,name,pass⟩
    refine ⟨k,b,name,?_⟩
    intro z response
    obtain ⟨addr,bump,frame,rest⟩ := pass z response
    rw [PlacementContext.run] at rest
    exact ⟨PlacementContextData.inputs h ready tail room rd allow chosen frame addr bump,rest⟩
  · rintro ⟨k,b,name,pass⟩
    refine ⟨k,b,name,?_⟩
    intro z response
    obtain ⟨facts,rest⟩ := pass z response
    have call := svc.order mask v op i ip chosen w ok
    unfold PlacementPagePass.Service at call
    rw [name] at call
    unfold PlacementPagePass.answer at call
    obtain ⟨y,result,key,bump,keep⟩ := PlacementPageFind.returned join (by omega)
      (by
        have fit : (buffer (stamp t)).toNat+40 = (stamp t).stackSp.toNat :=
          (PlacementBranchStart.frame (by omega : 40 ≤ (stamp t).stackSp.toNat)).level
        omega) call
    unfold page at response
    rw [result] at response
    cases response
    rw [PlacementContext.run]
    exact ⟨key,bump,keep,rest⟩

end Program.PlacementContextGate
