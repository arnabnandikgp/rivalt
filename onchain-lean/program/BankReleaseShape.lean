import BankReleaseRecords

namespace Program.BankReleaseShape
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire OwnerScratch
variable {q pid d o pos rec : Ptr}

structure Shape (xs : List SerializedAccSpec) (id : Pubkey) : Prop where
  owner : (descriptor xs 0).isDup = false
  domain : Field xs 1 82 id
  margin : Field xs 2 1698 id
  position : Field xs 3 157 id
  risk : Field xs 4 64 id
  record : Field xs 5 124 id
  ledger : Field xs 6 76 id

theorem originals {id : Pubkey} (sh : Shape xs id) : BankReleaseKeys.Prefix xs := by
  intro j lt
  have rank : j = 0 ∨ j = 1 ∨ j = 2 ∨ j = 3 ∨ j = 4 ∨ j = 5 ∨ j = 6 := by omega
  rcases rank with rfl|rfl|rfl|rfl|rfl|rfl|rfl
  · exact sh.owner
  · exact sh.domain.original
  · exact sh.margin.original
  · exact sh.position.original
  · exact sh.risk.original
  · exact sh.record.original
  · exact sh.ledger.original

theorem checked (h : BankObserved.Input s p xs len) (room : 600 ≤ s.stackSp.toNat)
    (cnt : 7 ≤ xs.length) (ok : ReleaseRoute.inspect (layout p xs len) s = .ok () t) :
    Shape xs (receiver s p xs len) ∧ Frame s t 600 := by
  simp only [ReleaseRoute.inspect,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireSigner_ok_iff,requireKeyEq_ok_iff] at ok
  obtain ⟨_,⟨mark,rfl⟩,_,⟨_,rfl⟩,_,d,_,m,_,⟨_,rfl⟩,_,pos,_,rec,l⟩ := ok
  obtain ⟨dh,df⟩ := BankObservationInputs.domain (by omega) d
  obtain ⟨mh,mf⟩ := BankCashCheck.margin (by have := df.level;omega) m
  have dm := compose df mf
  obtain ⟨ph,pf⟩ := BankReleaseScratch.position (by have := dm.level;omega) pos
  have before := compose dm pf
  obtain ⟨ah,⟨_,af,rh⟩,rf⟩ := BankReleaseRecords.result (by have := before.level;omega) rec
  have prior := compose before rf
  obtain ⟨lh,lf⟩ := BankCashCheck.ledger (by have := prior.level;omega) l
  exact ⟨⟨BankShape.original (BankDescriptor.valid h (by omega)) mark,
    BankDescriptor.passed h (by omega) (initial _) dh,BankDescriptor.passed h (by omega) df mh,
    BankDescriptor.passed h (by omega) dm ph,BankDescriptor.passed h (by omega) before ah,
    BankDescriptor.passed h (by omega) (compose before af) rh,
    BankDescriptor.passed h (by omega) prior lh⟩,compose prior lf⟩

end Program.BankReleaseShape
