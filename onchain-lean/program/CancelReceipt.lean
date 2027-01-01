import CancelImage
import PlaceReceipt

namespace Program.CancelReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedBytes (atOffset)
open RestingBalance (opened held readWord status)
open CancelFunds (active release)
open CollectSequence (bind refused)
variable {s t u : SvmState} {p expected total amount revision risk fee : Ptr}
    {row : Raw} {j : Nat} {expired : Bool}

open CancelFundsRead (Allowed fields)

open FundChunk (Chunk)
open CancelFunds (close)
variable {n : Nat} {xs ys : Bytes}

open CancelStores (image state)
open CancelSave (pad save signal)
variable {packed : Bool}

open CancelPadding (padded)

open CancelImage (saved result)
open PlaceReceipt (Result)

theorem persists (im : BytesAt s p xs) (len : xs.length = 390)
    (_wide : 201 ≤ j) (bound : j+57 ≤ 390) (above : s.stackSp.toNat ≤ p.toNat)
    (room : 232 ≤ s.stackSp.toNat) (revision total : Ptr) (expired packed : Bool) :
    ∃ t, signal p (atOffset p j) revision total expired packed s = .ok () t ∧
      Result s t p (result xs j revision expired packed) j total := by
  obtain ⟨u,op,h⟩ := saved im len bound revision expired packed
  have src : FundBuffer.Source u p (result xs j revision expired packed) :=
    ⟨h.write.data,by rw [h.level];exact above⟩
  obtain ⟨t,emit,event⟩ := RestingEmitted.receipt (j:=j)
    src (by rw [h.len];decide) (by rw [h.len];omega) (by rw [h.level];exact room) total
  refine ⟨t,?_,⟨⟨h.write.data.fits,?_⟩,?_,?_⟩⟩
  · rw [signal,bind op]
    exact emit
  · intro i hi
    have fit := h.write.data.fits
    rw [event.2 _ (by rw [h.level,u64_add_ofNat_toNat_noWrap (by omega)];omega),
      h.write.data.data]
  · intro z hi outside
    rw [event.2 _ (by rw [h.level];exact hi),h.frame z outside]
  · rw [event.trace]
    exact OwnerEmit.loggedTrace _ h.write.quiet

end Program.CancelReceipt
