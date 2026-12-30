import MakerQuoteBank

namespace Program.MakerQuoteAccess
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRoute (gate prepare Select update)
open MakerQuoteBank (Context)
open MakerWire (row)
open MakerDynamic (data)
open BankWire (message)
open GovernInput GovernCheck
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
  {e : MakerRule.Env} {keys : Nat → Key}
variable (h : Context s p xs len e keys)

def Ready (b a : Raw) (len : Ptr) (count : Nat) (e : MakerRule.Env) :=
  bound e b 619 bookTag (bookSeeds b) = true ∧
    (bound e a 82 priceTag (priceSeeds b a) = true ∧ key a 10 = b.account.key) ∧
    142 ≤ len.toNat ∧ count = 2

abbrev Prepared (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : MakerRule.Env) :=
  Ready (row s p xs 0) (row s p xs 1) len xs.length e

theorem sizes {b a : Raw} {count : Nat} (r : Ready b a len count e) :
    619 ≤ b.data.length ∧ 82 ≤ a.data.length := by
  simp only [Ready,bound,Bool.and_eq_true,decide_eq_true_eq] at r
  exact ⟨r.1.1.1.1.2,r.2.1.1.1.1.1.2⟩

include h

theorem spec (two : xs.length = 2) (uniq : BankOriginal.Unique xs) :
    Spec s (gate p len xs s) 192 (Prepared s p xs len e) := by
  have room := h.room
  have book := MakerQuoteBank.image h (by omega) (uniq 0 (by omega))
  have price := MakerQuoteBank.image h (by omega) (uniq 1 (by omega))
  have id := MakerQuoteBank.id h
  have one := MakerBound.bookBound book id (by omega) (h.lookup two)
  have next (t : SvmState)
      (ok : MakerPublish.book (accPtr p xs 0) (OwnerPair.program p xs len) s = .ok () t)
      (fr : Frame s t 104) :=
    let other := MakerBound.priceBound (MakerHeader.later price fr)
      (keyAfter id fr) (keyAfter book.info.address fr) (by have := fr.level;omega)
      (h.price two uniq t ok)
    combine other (fun _ _ _ => asSpec (MakerQuoteBank.last len (UInt64.ofNat xs.length) _))
  have both := combine one next
  rw [MakerRoute.countEq h.input.wire] at both
  exact both

theorem inputs (two : xs.length = 2) (uniq : BankOriginal.Unique xs)
    (fr : Frame s t 192) (good : Prepared s p xs len e) :
    MakerQuoteClock.Context t (data (accPtr p xs 0)) (data (accPtr p xs 1)) (OwnerPair.message p xs)
      (row s p xs 0) (row s p xs 1) (message s p xs len) e := by
  obtain ⟨nb,na⟩ := sizes good
  have book := MakerHeader.later (MakerQuoteBank.image h (by omega) (uniq 0 (by omega))) fr
  have price := MakerHeader.later (MakerQuoteBank.image h (by omega) (uniq 1 (by omega))) fr
  obtain ⟨hi,im,_⟩ := BankLayout.instruction h.input.wire h.input.low
  have level := fr.level
  have room := h.room
  have align := h.align
  have below := h.input.low
  have trace := fr.trace
  simp only [traceOf,Prod.mk.injEq] at trace
  exact ⟨⟨book.bytes,price.bytes,⟨OwnerScratch.keepInput im hi (GovernInput.below fr),by omega⟩,
    nb,na,by rw [message,BankWire.length];exact good.2.2.1,by omega⟩,book.above,price.above,
    by omega,by omega,by omega,trace.2.1.trans h.slot,by rw [trace.1,h.time]⟩

end Program.MakerQuoteAccess
