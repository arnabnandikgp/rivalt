import MakerInitEmit

namespace Program.MakerInitWrite
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open MakerDynamic (name data)
open MakerInitBook (save namedHeader)
open Governance (asBytes)

structure Input (s : SvmState) (owner book price ix : Ptr) (who b : Raw) (msg : Bytes) : Prop where
  ownerKey : BytesAt s (name owner) (asBytes who.account.key)
  bookKey : BytesAt s (name book) (asBytes b.account.key)
  zero : BytesAt s (data price) (List.replicate 82 0)
  signed : BytesAt s ix msg
  width : 577 ≤ msg.length
  room : 664 ≤ s.stackSp.toNat
  above : s.stackSp.toNat ≤ (name book).toNat
  before : (name owner).toNat+32 ≤ (data book).toNat
  keyBefore : (name book).toNat+32 ≤ (data book).toNat
  apart : (data book).toNat+619 ≤ (data price).toNat
  after : (data price).toNat+82 ≤ ix.toNat

structure Result (s t : SvmState) (book price : Ptr) (who b : Raw) (msg : Bytes)
    (bb pb : UInt8) : Prop where
  image : BytesAt t (data book) (bookData who msg bb)
  priceImage : BytesAt t (data price) (priceData b pb)
  eventLog : traceOf t = traceOf (OwnerTriple.logged s [configured who b msg])
  frame : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → ¬ inSpanNat (data book) 619 j →
    ¬ inSpanNat (data price) 82 j → t.mem j = s.mem j

theorem splitWrite : MakerInit.write owner book price ix bb pb = (do
    save (data book) (name owner) ix bb
    namedHeader (data price) (name book) 0x4b2724533d7f6b32 pb
    MakerInit.emit book) := by
  simp only [MakerInit.write,save,namedHeader,GovernRole.assoc,data,name]

theorem committed (h : Input s owner book price ix who b msg) (bb pb : UInt8) :
    ∃ t, MakerInit.write owner book price ix bb pb s = .ok () t ∧
      Result s t book price who b msg bb pb := by
  have order := h.apart
  have upper := h.after
  have nameBefore := h.keyBefore
  have above := h.above
  obtain ⟨u,wr,bookChunk⟩ := MakerInitBook.written h.ownerKey h.signed h.width h.before (by omega) bb
  have key := bookChunk.keep h.bookKey (.inr (by rw [asBytes,width];exact nameBefore))
  have zero := bookChunk.keep h.zero (.inl order)
  obtain ⟨v,wp,priceChunk⟩ := MakerInitPrice.written key zero (by omega) pb
  have still := priceChunk.keep key (.inr (by rw [asBytes,width];omega))
  have image := priceChunk.keep bookChunk.write.data (.inr (by rw [bookChunk.len];exact order))
  have level : v.stackSp = s.stackSp := priceChunk.level.trans bookChunk.level
  have space := h.room
  obtain ⟨t,emit,log,keep⟩ := MakerInitEmit.run h.width (s := v) (book := book)
    (who := who) (b := b) (bb := bb) (by rw [level];exact space)
    ⟨still,by rw [level];exact above⟩ ⟨image,by rw [level];change _ ≤ (data book).toNat;omega⟩
  have stable : OwnerScratch.Below v t t.stackSp := ⟨rfl,keep⟩
  refine ⟨t,?_,OwnerScratch.keepInput image (by rw [level];omega) stable,
    OwnerScratch.keepInput priceChunk.write.data (by rw [level];omega) stable,
    log.trans (OwnerEmit.loggedTrace _ (priceChunk.write.quiet.trans bookChunk.write.quiet)),?_⟩
  · rw [splitWrite,MakerClock.bind wr,MakerClock.bind wp]
    exact emit
  · intro j hi noBook noPrice
    exact (keep j (by rw [level];exact hi)).trans
      ((priceChunk.frame j noPrice).trans (bookChunk.frame j noBook))

end Program.MakerInitWrite
