import PlaceLayout

namespace Program.PlaceHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FundChunk (Chunk)
open Governance (asBytes)
variable {s t : SvmState} {p m f x id : Ptr}
    {margin financial signer : Key} {bump : UInt8}

theorem appendWord {xs : Bytes} {n : Nat} (c : Chunk s t p n xs) (v : Ptr)
    (room : p.toNat+n+8 ≤ 2^64) :
    ∃ u, storeU64 p (UInt64.ofNat n) v t = .ok () u ∧
      Chunk s u p (n+8) (xs ++ encode 8 v.toNat) := by
  have addr : (p+UInt64.ofNat n).toNat = p.toNat+n := u64_add_ofNat_toNat_noWrap (by omega)
  exact ⟨_,rfl,c.join (FundChunk.word t _ v (by rw [addr];exact room)) rfl (by omega)⟩

theorem build (ma : BytesAt s m (asBytes margin)) (fa : BytesAt s f (asBytes financial))
    (xa : BytesAt s x (asBytes signer)) (before : m.toNat+32 ≤ p.toNat)
    (record : f.toNat+32 ≤ p.toNat) (actor : x.toNat+32 ≤ p.toNat)
    (room : p.toNat+114 ≤ 2^64) (id : Ptr) (bump : UInt8) :
    ∃ t, PlaceStore.header p m f x id bump s = .ok () t ∧
      Chunk s t p 114 (PlaceLayout.header margin financial signer id bump) := by
  have h := StartWrite.beginRecord s p 0x68becf5a2b41977d bump (by omega)
  obtain ⟨u,c1,a⟩ := MakerInitSpan.append h ma 32 (width ..) (by decide) (by omega) (.inr before)
  obtain ⟨v,c2,b⟩ := appendWord a id (by omega)
  obtain ⟨w,c3,c⟩ := MakerInitSpan.append b fa 32 (width ..) (by decide) (by omega) (.inr record)
  obtain ⟨z,c4,d⟩ := MakerInitSpan.append c xa 32 (width ..) (by decide) (by omega) (.inr actor)
  refine ⟨z,?_,d⟩
  simp only [PlaceStore.header,Bind.bind,SolanaM.bind,storeU8,rawStoreU8,
    storeU64,rawStoreU64,UInt64.add_zero]
  change memcpy (p+10) m 32 _ = _ at c1
  change storeU64 p 42 id _ = _ at c2
  change memcpy (p+50) f 32 _ = _ at c3
  simp only [storeU64,rawStoreU64] at c2
  cases c2
  simp only [c1,c3];exact c4

end Program.PlaceHeader
