import PlaceNotify
import RestingEmitted

namespace Program.PlaceReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlaceWritten (Sources)
open PlaceSaved (stored)
open PlaceLayout (placed)
open PlaceShape (rows)
variable {s : SvmState} {p m f x ix : Ptr} {msg old : Bytes}
    {margin financial signer : Key} {packed : Bool}

structure Result (s t : SvmState) (p : Ptr) (data : Bytes) (j : Nat) (total : Ptr) : Prop where
  bytes : BytesAt t p data
  kept : ∀ z, s.stackSp.toNat ≤ UInt64.toNat z → ¬inSpanNat p 390 z → t.mem z = s.mem z
  trace : traceOf t = traceOf (OwnerTriple.logged s [RestingPayload.payload data j total])

theorem complete (src : Sources s p m f x ix margin financial signer msg)
    (fmt : PlaceShape.Format msg packed) (ok : PlaceTerms.Policy msg)
    (prior : BytesAt s p old) (len : old.length = 390)
    (above : s.stackSp.toNat ≤ p.toNat) (room : 232 ≤ s.stackSp.toNat)
    (id gen rev risk total : Ptr) (bump : UInt8) :
    ∃ t, PlaceNotify.persist p ix m f x id gen rev risk total bump packed s = .ok () t ∧
      Result s t p (stored packed old (placed msg margin financial signer id gen rev risk bump))
        (201+rows msg*44) total := by
  have bound := PlaceShape.fits fmt
  have small := PlaceLayout.count ok
  have n : loadU32 ix 140 s = .ok (s.readU32 (ix+140)) s := rfl
  have nn : (s.readU32 (ix+140)).toUInt64 = UInt64.ofNat (rows msg) := by
    have eq : (s.readU32 (ix+140)).toNat = rows msg := read32 src.message 140 (by omega)
    rw [← eq,← UInt32.toNat_toUInt64,UInt64.ofNat_toNat]
  obtain ⟨u,save,h⟩ := PlaceSaved.save src fmt ok prior len id gen rev risk bump
  have image : FundBuffer.Source u p
      (stored packed old (placed msg margin financial signer id gen rev risk bump)) :=
    ⟨h.write.data,by rw [h.level];exact above⟩
  obtain ⟨t,signal,event⟩ := RestingEmitted.receipt (j := 201+rows msg*44)
    image (by rw [h.len];decide) (by rw [h.len];omega) (by rw [h.level];exact room) total
  refine ⟨t,?_,⟨⟨h.write.data.fits,?_⟩,?_,?_⟩⟩
  · rw [PlaceNotify.persist,bind n,nn,bind save]
    rw [UInt64.ofNat_add,UInt64.ofNat_mul,← UInt64.add_assoc] at signal
    exact signal
  · intro i hi
    have fit := h.write.data.fits
    rw [event.2 _ (by rw [h.level,u64_add_ofNat_toNat_noWrap (by omega)];omega),
      h.write.data.data]
  · intro z hi outside
    rw [event.2 _ (by rw [h.level];exact hi),h.frame z outside]
  · rw [event.trace]
    exact OwnerEmit.loggedTrace _ h.write.quiet

end Program.PlaceReceipt
