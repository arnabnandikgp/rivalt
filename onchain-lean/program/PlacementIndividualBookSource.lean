import PlacementIndividualBookResult

namespace Program.PlacementIndividualBookSource
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementMarketMove (slot)
open PlacementIndividualBook (Input)
open PlacementIndividualBookFrame (Result Outside)
open PlaceWritten (Sources)
open Governance (asBytes)

variable {s t : SvmState} {m r p k x ix prev held total : Ptr} {opening done : Bool}
    {i : Nat} {ma rec : Raw} {raw msg data : Bytes} {margin financial actor : Key}

variable (h : Input s m r i ma rec raw)
    (out : Result s t m r i ma rec raw prev held total opening done)
include h out

theorem keep (z : Ptr)
    (whereAt : z.toNat < m.toNat ∨
      (r.toNat ≤ z.toNat ∧ z.toNat < r.toNat+108) ∨ r.toNat+124 ≤ z.toNat) :
    t.mem z = s.mem z := by
  have := h.apart
  have := h.small
  have := h.room.pos i (by omega)
  exact out.keep z (by unfold Outside;omega)

/-- Every source of the following individual write is still the
pre-booking source, including the unaltered 390-byte destination. -/
theorem writer (src : Sources s p k (r+10) x ix margin financial actor msg)
    (order : FundBuffer.Source s p data)
    (owner : k.toNat+32 ≤ m.toNat) (signer : x.toNat+32 ≤ m.toNat)
    (after : r.toNat+124 ≤ p.toNat) :
    Sources t p k (r+10) x ix margin financial actor msg ∧ FundBuffer.Source t p data := by
  have before (z : Ptr) (a : Key) (im : BytesAt s z (asBytes a)) (lo : z.toNat+32 ≤ m.toNat) :
      BytesAt t z (asBytes a) := by
    apply FundEvent.move im
    intro j _ lt
    rw [asBytes,width] at lt
    exact keep h out _ (by omega)
  have span : (r+10).toNat = r.toNat+10 :=
    u64_add_ofNat_toNat_noWrap (k:=10) (by have := p.toNat_lt;omega)
  have tail := src.after
  refine ⟨⟨before _ _ src.marginBytes owner,?_,before _ _ src.signerBytes signer,?_,
    src.before,src.record,src.actor,src.after⟩,⟨?_,by rw [out.level];exact order.above⟩⟩
  · apply FundEvent.move src.financialBytes
    intro j ge lt
    rw [asBytes,width] at lt
    exact keep h out _ (by omega)
  · exact FundEvent.move src.message (fun j ge _ => keep h out j (by omega))
  · exact FundEvent.move order.image (fun j ge _ => keep h out j (by omega))

end Program.PlacementIndividualBookSource
