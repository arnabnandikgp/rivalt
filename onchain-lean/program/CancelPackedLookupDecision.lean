import CancelPackedLookupFinish

namespace Program.CancelPackedLookupDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open IndividualRead (Codec terms)
open PackedBytes (atOffset)
open AccountImage (KeyAt asKey asByte keyEq)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height q m r a out id : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {market ma rec page : Raw} {k : Key} {bump : UInt8}

open CancelLookupLink (Linked)
open CancelPickRule (Selected)

open CancelGateInput (slots rows)
open PlacementOrderAccount (Valid)
open PlacementBranchStart (buffer prepared)
open CancelPackedLookupHeader (Location Tagged Identity)
variable {used : Nat}

open CancelPackedLookupInput (first Prepared address tail record signed)

open CancelPackedLookupFind (answer derive finish call)

variable (h : CancelGateInput.Input s p xs len e) (fr : Frame s t used)
    (fmt : CancelShape.Format (BankWire.message s p xs len) true)
    (space : 120 ≤ t.stackSp.toNat)

structure Ready (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) : Prop where
  prepared : Prepared e (rows s p xs) (signed s p len xs)
  format : byte (rows s p xs).order 8 = 1
  number : byte (rows s p xs).order 106 < 2
  margin : key (rows s p xs).order 10 = (rows s p xs).ma.account.key
  financial : key (rows s p xs).order 42 = key (rows s p xs).exec 10
  address : answer t p len xs =
    some ((rows s p xs).order.account.key,byte (rows s p xs).order 9)
  selected : Selected (rows s p xs).order (signed s p len xs)
  linked : Linked (record s p xs (signed s p len xs)) (rows s p xs).exec (rows s p xs).market

include h fr fmt space

theorem accepted (op : CancelPackedLookupInput.run p len xs t = .ok out u) :
    Ready s t p xs len e ∧ out = tail s p xs (signed s p len xs) ∧ Frame t u 120 := by
  rw [CancelPackedLookupFind.parts,bind (CancelPackedLookupInput.load h fr fmt),
    bind_ok_iff,OwnerContext.one] at op
  obtain ⟨z,first,rest⟩ := op
  obtain ⟨prepared,same⟩ := (CancelPackedLookupInput.checked h fr).mp first
  subst z
  obtain ⟨k,b,v,found,afterCall,addr,post⟩ := CancelPackedLookupFind.reached space rest
  obtain ⟨⟨ver,num,margin,financial,addrEq,bumpEq⟩,selected,linked,whereAt,last⟩ :=
    (CancelPackedLookupFinish.checked h prepared.2.1 (compose fr afterCall) addr).mp post
  subst k b u
  exact ⟨⟨prepared,ver,num,margin,financial,found,selected,linked⟩,whereAt,afterCall⟩

theorem complete :
    (∃ u, CancelPackedLookupInput.run p len xs t = .ok out u) ↔
      Ready s t p xs len e ∧ out = tail s p xs (signed s p len xs) := by
  constructor
  · rintro ⟨u,op⟩
    obtain ⟨ready,eq,_⟩ := accepted h fr fmt space op
    exact ⟨ready,eq⟩
  · rintro ⟨ready,eq⟩
    obtain ⟨v,hit,afterCall,addr⟩ := CancelPackedLookupFind.returned space ready.address
    have pre := (CancelPackedLookupInput.checked h fr).mpr ⟨ready.prepared,rfl⟩
    refine ⟨v,?_⟩
    rw [CancelPackedLookupFind.parts,bind (CancelPackedLookupInput.load h fr fmt),bind pre,
      call,bind (PlacementBranchStart.allocated t),bind hit]
    exact (CancelPackedLookupFinish.checked h ready.prepared.2.1 (compose fr afterCall) addr).mpr
      ⟨⟨ready.format,ready.number,ready.margin,ready.financial,rfl,rfl⟩,ready.selected,ready.linked,eq,rfl⟩

end Program.CancelPackedLookupDecision
