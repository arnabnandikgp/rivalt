import MakerQuoteRoute

namespace Program.MakerQuoteCaller
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerLookup
open MakerIdentity (version link)
variable {s t : SvmState} {book acc pid buf n off tag : Ptr}

theorem copy (s : SvmState) (p : Ptr) (bs : Bytes) :
    (s.writeBytes p bs).callerProgramId = s.callerProgramId := by
  induction bs generalizing s p with
  | nil => rfl
  | cons b xs ih => rw [SvmState.writeBytes,ih];rfl

theorem verify (ok : MakerAddress.verify acc pid buf n off s = .ok () t) :
    t.callerProgramId = s.callerProgramId := by
  rw [MakerAddress.verify,bind_ok_iff] at ok
  obtain ⟨code,w,created,rest⟩ := ok
  simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,beq_iff_eq,requireKeyEq_ok_iff] at rest
  obtain ⟨v,⟨rfl,rfl⟩,_,rfl⟩ := rest
  obtain ⟨bs,_,rfl⟩ := OwnerScratch.addressResult _ _ _ _ _ _ created
  exact copy ..

theorem record (ok : MakerPublish.record acc pid n tag s = .ok () t) : t = s := by
  simp [MakerPublish.record,Owner.check,AccountView.dataLen,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireKeyEq_ok_iff,require_ok_iff] at ok
  grind

theorem word (s : SvmState) (p x : Ptr) :
    (s.writeU64 p x).callerProgramId = s.callerProgramId := by rfl

theorem pair (s : SvmState) (p i q n : Ptr) :
    (OwnerScratch.pair s p i q n).callerProgramId = s.callerProgramId := by
  simp only [OwnerScratch.pair,word]

theorem bookId (ok : MakerPublish.book book pid s = .ok () t) : t.callerProgramId = s.callerProgramId := by
  rw [MakerIdentity.bookParts] at ok
  simp only [bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨v,header,u,key,last⟩ := ok
  have first := record header
  subst v
  have eq : t = u := by
    simp [version,bind_ok_iff,require_ok_iff] at last
    grind
  subst t
  have call : MakerAddress.verify book pid (s.stackSp-104) 4 72 (bookArgs s book) = .ok () u := key
  rw [verify call]
  simp only [bookArgs,pair,word]

theorem priceId (ok : MakerPublish.price acc book pid s = .ok () t) :
    t.callerProgramId = s.callerProgramId := by
  rw [MakerIdentity.priceParts] at ok
  simp only [bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨v,header,u,key,z,linked,last⟩ := ok
  have first := record header
  subst v
  have eq : t = u := by
    simp [version,bind_ok_iff,require_ok_iff] at last
    simp [link,requireKeyEq_ok_iff] at linked
    grind
  subst t
  have call : MakerAddress.verify acc pid (s.stackSp-88) 3 56 (priceArgs s book acc) = .ok () u := key
  rw [verify call]
  simp only [priceArgs,pair,word]

end Program.MakerQuoteCaller
