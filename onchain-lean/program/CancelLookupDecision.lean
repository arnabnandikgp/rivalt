import CancelLookupFind

namespace Program.CancelLookupDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open IndividualRead (Codec terms)
open PackedBytes (atOffset)
open AccountImage (KeyAt asKey asByte keyEq)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height q m r a out : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {market ma rec row : Raw} {k : Key} {bump : UInt8}

open CancelGateInput (slots rows)
open PlacementOrderAccount (Valid)
open PlacementBranchStart (buffer prepared)
open CancelLookupLink (Identity Linked)
variable {used : Nat}

open CancelLookupInput (first Prepared tail)

open CancelLookupFind (answer legacy finish call)
variable (h : CancelGateInput.Input s p xs len e) (fr : Frame s t used)
    (space : 96 ≤ t.stackSp.toNat)

def Ready (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) :=
  let y := rows s p xs
  Prepared e y ∧ key y.order 10 = y.ma.account.key ∧ byte y.order 8 = 7 ∧
    answer t p len xs = some (y.order.account.key,byte y.order 9) ∧ Linked y.order y.exec y.market

include h in
theorem finishAt (valid : Valid (rows s p xs).order e.runtime.clearing false)
    (frame : Frame s v used) (addr : KeyAt v a k) :
    let y := rows s p xs
    finish p xs a bump q v = .ok out u ↔
      Identity y.ma.account.key y.order k bump ∧ Linked y.order y.exec y.market ∧ out = q ∧ u = v := by
  have im := CancelGateInput.images h
  have order := CancelLookupInput.image h frame valid
  have pre (endAt : SvmState) := CancelLookupLink.identity (t:=endAt) (bump:=bump) order.bytes valid.2.2.2
    (keyAfter im.ma.info.address frame).bytes.data order.info.address.bytes.data addr
  have post (endAt : SvmState) := CancelLookupLink.checked (t:=endAt) order.bytes valid.2.2.2
    (after im.exec frame).bytes im.execSize (after im.market frame).bytes im.marketSize
  simp only [finish,bind_ok_iff,OwnerContext.one,pure_ok_iff]
  constructor
  · rintro ⟨z,first,w,second,eq,endAt⟩
    obtain ⟨id,same⟩ := (pre z).mp first
    subst z
    obtain ⟨linked,matchKey⟩ := (post w).mp second
    exact ⟨id,linked,eq,endAt.trans matchKey⟩
  · rintro ⟨id,linked,eq,endAt⟩
    exact ⟨v,(pre v).mpr ⟨id,rfl⟩,v,(post v).mpr ⟨linked,rfl⟩,eq,endAt⟩

include h fr space

theorem accepted (op : CancelLookupInput.run p len xs t = .ok out u) :
    Ready s t p xs len e ∧ out = tail s p xs ∧ Frame t u 96 := by
  rw [CancelLookupFind.parts,bind_ok_iff] at op
  obtain ⟨q,z,first,rest⟩ := op
  obtain ⟨prepared,eq,same⟩ := (CancelLookupInput.checked h fr).mp first
  subst z q
  obtain ⟨k,b,v,found,afterCall,addr,post⟩ := CancelLookupFind.reached space rest
  obtain ⟨⟨margin,ver,addrEq,bumpEq⟩,linked,whereAt,last⟩ :=
    (finishAt h prepared.1 (compose fr afterCall) addr).mp post
  subst k b u
  exact ⟨⟨prepared,margin,ver,found,linked⟩,whereAt,afterCall⟩

theorem complete :
    (∃ u, CancelLookupInput.run p len xs t = .ok out u) ↔ Ready s t p xs len e ∧ out = tail s p xs := by
  constructor
  · rintro ⟨u,op⟩
    obtain ⟨ready,eq,_⟩ := accepted h fr space op
    exact ⟨ready,eq⟩
  · rintro ⟨⟨valid,margin,ver,found,linked⟩,eq⟩
    obtain ⟨v,hit,afterCall,addr⟩ := CancelLookupFind.returned space found
    have pre := (CancelLookupInput.checked h fr).mpr ⟨valid,rfl,rfl⟩
    refine ⟨v,?_⟩
    rw [CancelLookupFind.parts,bind pre,call,bind (PlacementBranchStart.allocated t),bind hit]
    exact (finishAt h valid.1 (compose fr afterCall) addr).mpr
      ⟨⟨margin,ver,rfl,rfl⟩,linked,eq,rfl⟩

end Program.CancelLookupDecision
