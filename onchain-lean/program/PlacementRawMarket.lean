import PlacementRawHeader

namespace Program.PlacementRawMarket
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput BankObserved
open AccountView (keyPtr dataPtr)
variable {s t u : SvmState} {q d m pid src size tag : Ptr} {name : UInt32}

theorem listing (room : 176 ≤ s.stackSp.toNat)
    (ok : PlacementHeaders.listing d m q pid s = .ok () t) :
    Checked s m pid 83 ∧ (∃ u, Frame s u 88 ∧ Checked u q pid 51) ∧ Frame s t 176 := by
  rw [PlacementListing.parts] at ok
  simp only [bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,first,v,pair,w,lookup,tail⟩ := ok
  change (Govern.record m pid 83 0x9ac6e30037d5bedb >>= fun _ => GovernLookup.marketKey m pid) s = _ at first
  rw [bind_ok_iff,OwnerContext.one] at first
  obtain ⟨_,cfg,look⟩ := first
  obtain ⟨mc,rfl⟩ := BankObserved.header cfg
  have f := BankLookup.market (by omega) look
  simp only [PlacementListing.links,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff] at pair
  obtain ⟨z,⟨_,same⟩,record⟩ := pair
  subst z
  obtain ⟨sc,eq⟩ := BankObserved.header record
  subst v
  have space : 88 ≤ u.stackSp.toNat := by have := f.level;omega
  obtain ⟨top,args,quiet⟩ := BankScratch.three (q:=q) space 0x65746174736d (dataPtr m+42) 4
  have same : t = w := by
    simp [PlacementListing.active,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
      loadU8,rawLoadU8,require_ok_iff,and_assoc] at tail
    exact tail.2.1
  subst t
  exact ⟨mc,⟨u,f,sc⟩,compose f (BankScratch.finish (q:=q) (pid:=pid) (count:=3) (off:=56)
    args top (by decide) quiet lookup)⟩

theorem snapshot (room : 112 ≤ s.stackSp.toNat)
    (ok : PlacementHeaders.snapshot d m q pid s = .ok () t) :
    Checked s q pid 243 ∧ Frame s t 112 := by
  have parts : PlacementHeaders.snapshot d m q pid =
      (PlacementRisk.inspect d m q pid >>= fun _ => GovernLookup.riskKey d m q pid) := by
    simp only [PlacementRisk.inspect,GovernRole.assoc]
    rfl
  rw [parts,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,front,lookup⟩ := ok
  simp only [PlacementRisk.inspect,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff] at front
  obtain ⟨a,head,b,⟨_,eq1⟩,c,⟨_,eq2⟩,rest⟩ := front
  subst c b
  obtain ⟨record,eq⟩ := PlacementRawHeader.header head
  subst a
  simp [loadU32,rawLoadU32,require_ok_iff] at rest
  have same : u = s := by grind
  subst u
  exact ⟨record,BankActiveScratch.riskKeyFrame room lookup⟩

theorem layout (room : 96 ≤ s.stackSp.toNat)
    (ok : PlacementHeaders.layout d m q pid s = .ok () t) :
    Checked s q pid 64 ∧ Frame s t 96 := by
  have shape : Register.layout q pid =
      (Govern.record q pid 64 0xd6f0d82b7c842afb 6021 >>= fun _ => RegisterLookup.layoutKey q pid) := rfl
  simp only [PlacementHeaders.layout,shape,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff] at ok
  obtain ⟨u,⟨z,record,lookup⟩,v,⟨_,eq⟩,last⟩ := ok
  obtain ⟨header,eq2⟩ := BankObserved.header record
  subst v z
  simp [loadU32,rawLoadU32,require_ok_iff] at last
  obtain ⟨_,eq3⟩ := last
  subst t
  exact ⟨header,BankActiveScratch.layoutKeyFrame room lookup⟩

end Program.PlacementRawMarket
