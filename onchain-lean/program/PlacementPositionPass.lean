import PlacementPositionRoute
import PlacementBufferFrame

namespace Program.PlacementPositionPass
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

open PlacementPositionRoute (start selected parts)
open PlacementPositionRule (Service)

theorem accepted (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (fr : Frame s v used) (room : 112 ≤ v.stackSp.toNat)
    (svc : ∀ i ip, Chosen s p xs e i ip → Service v p len xs i e (rows s p xs).ma ip) :
    next s t p len clock xs mask v = .ok () u ↔
      ∃ i ip, Chosen s p xs e i ip ∧ Named e (rows s p xs).ma ip ∧
        ∀ w, address p len xs i v = .ok () w →
          Frame v w 112 ∧ start s t p len clock xs mask i w = .ok () u := by
  constructor
  · intro ok
    have run := ok
    rw [parts,bind_ok_iff] at run
    obtain ⟨i,_,found,_⟩ := run
    obtain ⟨⟨ip,chosen⟩,_⟩ := (PlacementChosen.decision h ready tail fr).mp found
    rw [selected h ready tail fr chosen,bind_ok_iff,OwnerContext.one] at ok
    obtain ⟨w,op,rest⟩ := ok
    have check := PlacementPositionRule.checked h ready tail fr chosen room (svc i ip chosen)
    refine ⟨i,ip,chosen,check.iff.mp ⟨w,op⟩,?_⟩
    intro z pass
    rw [op] at pass
    cases pass
    exact ⟨check.frame w op,rest⟩
  · rintro ⟨i,ip,chosen,named,rest⟩
    have check := PlacementPositionRule.checked h ready tail fr chosen room (svc i ip chosen)
    obtain ⟨w,op⟩ := check.iff.mpr named
    rw [selected h ready tail fr chosen,bind op]
    exact (rest w op).2

end Program.PlacementPositionPass
