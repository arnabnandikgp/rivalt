import PlaceClear

namespace Program.PlaceSaved
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open FundChunk (Chunk)
open Governance (asBytes)
open PlaceWritten (Sources)
variable {s t : SvmState} {p m f x ix : Ptr} {msg old : Bytes}
    {margin financial signer : Key} {packed : Bool}

def stored (packed : Bool) (old data : Bytes) :=
  data ++ (if packed then List.replicate 390 0 else old).drop data.length

theorem keep (src : Sources s p m f x ix margin financial signer msg)
    (z : Chunk s t p 390 old) : Sources t p m f x ix margin financial signer msg := by
  refine ⟨z.keep src.marginBytes (.inr ?_),z.keep src.financialBytes (.inr ?_),
    z.keep src.signerBytes (.inr ?_),z.keep src.message (.inl src.after),
    src.before,src.record,src.actor,src.after⟩
  · rw [asBytes,width];exact src.before
  · rw [asBytes,width];exact src.record
  · rw [asBytes,width];exact src.actor

theorem save (src : Sources s p m f x ix margin financial signer msg)
    (fmt : PlaceShape.Format msg packed) (ok : PlaceTerms.Policy msg)
    (prior : BytesAt s p old) (len : old.length = 390)
    (id gen rev risk : Ptr) (bump : UInt8) :
    ∃ t, PlaceRow.save p ix m f x id gen rev risk bump packed s = .ok () t ∧
      Chunk s t p 390 (stored packed old
        (PlaceLayout.placed msg margin financial signer id gen rev risk bump)) := by
  have count := PlaceLayout.count ok
  have small : 258 + PlaceShape.rows msg * 44 ≤ 390 := by omega
  rw [stored,PlaceLayout.widthOf fmt]
  cases packed
  · obtain ⟨t,op,c⟩ := PlaceWritten.place src fmt ok id gen rev risk bump
    refine ⟨t,?_,PlaceClear.suffix prior len c small⟩
    simp only [PlaceRow.save,Bool.false_eq_true,ite_false]
    exact op
  · have nz : p ≠ 0 := by
      have := src.before
      rw [ne_eq,← UInt64.toNat_inj,UInt64.toNat_zero];omega
    obtain ⟨u,clear,z⟩ := PlaceClear.clear p s nz (by have := prior.fits;omega)
    obtain ⟨t,op,c⟩ := PlaceWritten.place (keep src z) fmt ok id gen rev risk bump
    refine ⟨t,?_,PlaceClear.overlay z (PlaceClear.suffix z.write.data z.len c small)⟩
    simp only [PlaceRow.save,ite_true]
    rw [bind clear];exact op

end Program.PlaceSaved
