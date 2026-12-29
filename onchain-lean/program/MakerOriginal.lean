import MakerWire

namespace Program.MakerOriginal
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic
open GovernInput GovernCheck
variable {pid len count : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}
open BankWire MakerGuard MakerRoute MakerWire
open BankTable (descriptor)
variable (h : Context s p xs len e keys)

theorem marked {n tag : Ptr} (ok : MakerPublish.record acc pid n tag s = .ok () t) :
    s.mem acc = ABI.nonDupMarker := by
  rw [MakerPublish.record,bind_ok_iff] at ok
  obtain ⟨_,_,marker,_⟩ := ok
  exact ((requireNonDup_ok_iff ..).mp marker).1

theorem bookMarker (ok : MakerPublish.book book pid s = .ok () t) :
    s.mem book = ABI.nonDupMarker := by
  rw [MakerIdentity.bookParts,bind_ok_iff] at ok
  obtain ⟨_,_,head,_⟩ := ok
  exact marked head

theorem priceMarker (ok : MakerPublish.price acc book pid s = .ok () t) :
    s.mem acc = ABI.nonDupMarker := by
  rw [MakerIdentity.priceParts,bind_ok_iff] at ok
  obtain ⟨_,_,head,_⟩ := ok
  exact marked head

include h

theorem original (ok : gate p len xs s = .ok () t) :
    xs.length = 3 ∧ BankOriginal.Unique xs := by
  have count := (MakerGuard.enough ok).2
  rw [countEq h.input.wire] at count
  simp only [gate,prepare,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,requireWritable_ok_iff] at ok
  obtain ⟨v,⟨_,rfl⟩,w,one,u,⟨_,rfl⟩,_,two,_⟩ := ok
  have orig := BankDescriptor.original h.input (i := 1) (by omega)
    (BankObserved.initial _) (bookMarker one)
  have room := h.room
  have lookup := MakerBound.bookBound (MakerWire.image h (by omega) orig) (MakerWire.id h)
    (by omega) (h.service count orig)
  have last := BankDescriptor.original h.input (i := 2) (by omega) (lookup.frame _ one)
    (priceMarker two)
  refine ⟨count,?_⟩
  intro i hi
  match i with
  | 0 => exact MakerWire.first h hi
  | 1 => exact orig
  | 2 => exact last
  | i+3 => omega

end Program.MakerOriginal
