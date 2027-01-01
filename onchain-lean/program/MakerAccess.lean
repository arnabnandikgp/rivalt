import MakerGuard

namespace Program.MakerAccess
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic
open GovernInput GovernCheck
variable {pid len count : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}

open MakerGuard MakerLookup

structure Services (s : SvmState) (book acc pid : Ptr) (e : MakerRule.Env) (b a : Raw) : Prop where
  bookKey : 619 ≤ b.data.length → bookResult s book pid = e.address (bookSeeds b)
  price : ∀ t, MakerPublish.book book pid s = .ok () t →
    82 ≤ a.data.length → priceResult t book acc pid = e.address (priceSeeds b a)

structure Input (s : SvmState) (actor book acc pid : Ptr) (e : MakerRule.Env)
    (who b a : Raw) : Prop where
  signer : s.readU8 (actor+ABI.accIsSignerOffset) ≠ 0 ↔ who.signer = true
  writable : s.readU8 (acc+ABI.accIsWritableOffset) ≠ 0 ↔ a.account.writable = true
  flag : s.stackSp.toNat ≤ (acc+ABI.accIsWritableOffset).toNat
  id : Address.Stored s pid e.program
  bookData : MakerHeader.Image s book b
  price : MakerHeader.Image s acc a
  room : 192 ≤ s.stackSp.toNat
  service : Services s book acc pid e b a

theorem signed (h : Input s actor book acc pid e who b a) (t : SvmState) :
    requireSigner actor Err.missingRequiredSignature s = .ok () t ↔ who.signer = true ∧ t = s := by
  rw [requireSigner_ok_iff,h.signer]

theorem writable (h : Input s actor book acc pid e who b a) (fr : Frame s t 104) (u : SvmState) :
    requireWritable acc 2000 t = .ok () u ↔ a.account.writable = true ∧ u = t := by
  rw [requireWritable_ok_iff,SvmState.readU8,fr.keep _ h.flag]
  exact and_congr_left' h.writable

theorem authorized (h : Input s actor book acc pid e who b a) (len count : Ptr) :
    Spec s (prepare actor book acc pid len count s) 192 (Ready e who b a len count) := by
  have room := h.room
  have one := MakerBound.bookBound h.bookData h.id (by omega) h.service.bookKey
  have two (t : SvmState) (ok : MakerPublish.book book pid s = .ok () t) (fr : Frame s t 104) :=
    let price := MakerBound.priceBound (MakerHeader.later h.price fr)
      (keyAfter h.id fr) (keyAfter h.bookData.info.address fr) (by have := fr.level;omega)
      (h.service.price t ok)
    GovernCheck.before (writable h fr)
      (combine price (fun _ _ _ => asSpec (last len count _)))
  exact GovernCheck.before (signed h) (combine one two)

end Program.MakerAccess
