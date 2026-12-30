import PlaceIntent

namespace Program.PlaceWritten
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open FundChunk (Chunk)
open Governance (asBytes)
variable {s t : SvmState} {p m f x ix id gen rev risk : Ptr} {msg : Bytes}
    {margin financial signer : Key} {bump : UInt8} {packed : Bool}

structure Sources (s : SvmState) (p m f x ix : Ptr) (margin financial signer : Key)
    (msg : Bytes) : Prop where
  marginBytes : BytesAt s m (asBytes margin)
  financialBytes : BytesAt s f (asBytes financial)
  signerBytes : BytesAt s x (asBytes signer)
  message : BytesAt s ix msg
  before : m.toNat+32 ≤ p.toNat
  record : f.toNat+32 ≤ p.toNat
  actor : x.toNat+32 ≤ p.toNat
  after : p.toNat+390 ≤ ix.toNat

theorem place (src : Sources s p m f x ix margin financial signer msg)
    (fmt : PlaceShape.Format msg packed) (ok : PlaceTerms.Policy msg)
    (id gen rev risk : Ptr) (bump : UInt8) :
    ∃ t, PlaceStore.place p ix m f x id gen rev risk bump s = .ok () t ∧
      Chunk s t p (258+PlaceShape.rows msg*44)
        (PlaceLayout.placed msg margin financial signer id gen rev risk bump) := by
  have size := PlaceShape.fits fmt
  have count := PlaceLayout.count ok
  have after := src.after
  have room := ix.toNat_lt
  have n : loadU32 ix 140 s = .ok (s.readU32 (ix+140)) s := rfl
  have nn : (s.readU32 (ix+140)).toUInt64 = UInt64.ofNat (PlaceShape.rows msg) := by
    have eq : (s.readU32 (ix+140)).toNat = PlaceShape.rows msg := read32 src.message 140 (by omega)
    rw [← eq,← UInt32.toNat_toUInt64,UInt64.ofNat_toNat]
  have q : loadU64 ix 68 s = .ok (PlaceTerms.word msg 68) s := by
    have eq : s.readU64 (ix+68) = PlaceTerms.word msg 68 := PlaceTerms.atWord src.message 68 (by omega)
    rw [← eq];rfl
  have e : loadU64 ix 84 s = .ok (PlaceTerms.word msg 84) s := by
    have eq : s.readU64 (ix+84) = PlaceTerms.word msg 84 := PlaceTerms.atWord src.message 84 (by omega)
    rw [← eq];rfl
  obtain ⟨u,one,h⟩ := PlaceHeader.build src.marginBytes src.financialBytes src.signerBytes
    src.before src.record src.actor (by omega) id bump
  have addr : (p+114).toNat = p.toNat+114 := u64_add_ofNat_toNat_noWrap (a := p) (k := 114) (by omega)
  obtain ⟨v,two,i⟩ := PlaceIntent.build (p := p+114) (h.keep src.message (.inl (by omega)))
    fmt (by omega)
  have prefixDone := h.join i rfl (by omega)
  have whereAt : p+201+UInt64.ofNat (PlaceShape.rows msg)*44 =
      p+UInt64.ofNat (114+(87+PlaceShape.rows msg*44)) := by
    simp only [UInt64.ofNat_add,UInt64.ofNat_mul,← UInt64.add_assoc]
    rw [UInt64.add_assoc p (UInt64.ofNat 114)];rfl
  have loc : (p+201+UInt64.ofNat (PlaceShape.rows msg)*44).toNat =
      p.toNat + (114+(87+PlaceShape.rows msg*44)) := by
    rw [whereAt];exact u64_add_ofNat_toNat_noWrap (by omega)
  obtain ⟨w,three,b⟩ := PlaceBalance.build v (p+201+UInt64.ofNat (PlaceShape.rows msg)*44)
    gen rev (PlaceTerms.word msg 68) risk (PlaceTerms.word msg 84) (by omega)
  have done := prefixDone.join b whereAt (by omega)
  rw [show 114+(87+PlaceShape.rows msg*44)+57 = 258+PlaceShape.rows msg*44 by omega] at done
  refine ⟨w,?_,done⟩
  rw [PlaceStore.place,bind n,nn,bind q,bind e,bind one,bind two]
  exact three

end Program.PlaceWritten
