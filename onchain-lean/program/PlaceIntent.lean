import PlaceBalance

namespace Program.PlaceIntent
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open FundChunk (Chunk)
variable {s t : SvmState} {p ix : Ptr} {msg : Bytes}
      {packed : Bool}

theorem build (im : BytesAt s ix msg) (fmt : PlaceShape.Format msg packed)
    (after : p.toNat+87+PlaceShape.rows msg*44 ≤ ix.toNat) :
    ∃ t, PlaceStore.intent p ix (UInt64.ofNat (PlaceShape.rows msg)) s = .ok () t ∧
      Chunk s t p (87+PlaceShape.rows msg*44) (PlaceLayout.intent msg) := by
  have width := PlaceShape.fits fmt
  have full := fmt.2.2
  unfold PlaceShape.revision at full
  have fit := im.fits
  have addr : (ix+UInt64.ofNat 28).toNat = ix.toNat+28 := u64_add_ofNat_toNat_noWrap (by omega)
  have first := FundChunk.part im 28 32 (by omega)
  obtain ⟨t,c1,a⟩ := MakerInitSpan.copy (p := p) first 32
    (by change _ = 32;simp;omega) (by change p.toNat+32 ≤ _;omega)
    (.inl (by change p.toNat+32 ≤ _;omega))
  change Chunk s t p 32 _ at a
  obtain ⟨u,c2,b⟩ := MakerInitSpan.field a im 61 7 (by omega) (by omega)
  obtain ⟨v,c3,c⟩ := MakerInitSpan.field b im 8 20 (by omega) (by omega)
  obtain ⟨w,c4,d⟩ := MakerInitSpan.field c im 76 8 (by omega) (by omega)
  obtain ⟨z,c5,e⟩ := MakerInitSpan.field d im 124 (20+PlaceShape.rows msg*44)
    (by omega) (by omega) (by omega)
  rw [show 32+7+20+8+(20+PlaceShape.rows msg*44) = 87+PlaceShape.rows msg*44 by omega] at e
  refine ⟨z,?_,e⟩
  change memcpy p (ix+28) 32 s = _ at c1
  change memcpy (p+32) (ix+61) 7 t = _ at c2
  change memcpy (p+39) (ix+8) 20 u = _ at c3
  change memcpy (p+59) (ix+76) 8 v = _ at c4
  change memcpy (p+67) (ix+124) (UInt64.ofNat (20+PlaceShape.rows msg*44)) w = _ at c5
  rw [UInt64.ofNat_add,UInt64.ofNat_mul] at c5
  rw [PlaceStore.intent,bind c1,bind c2,bind c3,bind c4]
  exact c5

end Program.PlaceIntent
