import PlacementRawMarket

namespace Program.PlacementRawFinancial
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput BankObserved
open AccountView (keyPtr dataPtr)
variable {s t u : SvmState} {q d m pid src size tag : Ptr} {name : UInt32}

theorem margin (room : 104 ≤ s.stackSp.toNat)
    (address : Checked s m pid 1698 → ∃ k, Address.Stored s (keyPtr m) k)
    (ok : PlacementMargin.check d m pid s = .ok () t) :
    Checked s m pid 1698 ∧ Frame s t 104 := by
  simp only [PlacementMargin.check,PlacementMargin.first,bind_ok_iff,OwnerContext.one,
    requireWritable_ok_iff] at ok
  obtain ⟨v,⟨z,head,_,write⟩,w,lookup,last⟩ := ok
  obtain ⟨checked,same⟩ := PlacementRawHeader.header head
  subst v z
  obtain ⟨k,key⟩ := address checked
  have fr := (StartSeeds.recordAddress key room).frame _ lookup
  have done : t = w := by
    simp [PlacementMargin.last,OrderStart.current,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
      loadU16,rawLoadU16,loadU8,rawLoadU8,require_ok_iff,and_assoc] at last
    grind
  subst t
  exact ⟨checked,fr⟩

theorem execution (room : 88 ≤ s.stackSp.toNat)
    (ok : PlacementExecutionRecord.check d m q pid s = .ok () t) :
    Checked s q pid 124 ∧ Frame s t 88 := by
  simp only [PlacementExecutionRecord.check,PlacementExecutionRecord.first,bind_ok_iff,
    OwnerContext.one,requireWritable_ok_iff] at ok
  obtain ⟨v,⟨z,head,_,write⟩,w,lookup,last⟩ := ok
  obtain ⟨checked,same⟩ := BankObserved.header head
  subst v z
  have done : t = w := by
    simp [PlacementExecutionRecord.last,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
      loadU8,rawLoadU8,require_ok_iff,and_assoc] at last
    grind
  subst t
  exact ⟨checked,PlacementRawHeader.seed room lookup⟩

theorem financial (room : 192 ≤ s.stackSp.toNat)
    (address : Checked s m pid 1698 → ∃ k, Address.Stored s (keyPtr m) k)
    (ok : PlacementHeaders.financial d m q pid s = .ok () t) :
    Checked s m pid 1698 ∧ (∃ v, Frame s v 104 ∧ Checked v q pid 124) ∧ Frame s t 192 := by
  rw [PlacementFinancial.parts,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨v,ma,recOk⟩ := ok
  obtain ⟨checked,fr⟩ := margin (by omega) address ma
  obtain ⟨record,tail⟩ := execution (by have := fr.level;omega) recOk
  exact ⟨checked,⟨v,fr,record⟩,compose fr tail⟩

end Program.PlacementRawFinancial
