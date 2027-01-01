import StartGrant
import MakerInitPrice

namespace Program.StartWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open StartRule (header created)
open AccountView (keyPtr dataPtr)
open FundChunk (Chunk)
open Governance (asBytes)
variable {s t u : SvmState} {m y p n ix : Ptr} {a d : Row} {msg : Bytes} {bump : UInt8} {ma : Raw}
    {bs : Bytes}

/-- Keep the zero allocation after a short header. This also covers an
empty packed page, with a different initialized prefix and tail width. -/
theorem vacant {i n : Nat} (fresh : BytesAt s p (List.replicate (i+n) 0))
    (filled : Chunk s t p i bs) (positive : 0 < n) : Chunk s t p (i+n) (bs ++ List.replicate n 0) := by
  have room := fresh.fits
  rw [List.length_replicate] at room
  have addr : (p+UInt64.ofNat i).toNat = p.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  have src := FundChunk.part fresh i n (by simp) positive
  rw [List.drop_replicate,List.take_replicate,Nat.add_sub_cancel_left,Nat.min_self] at src
  have tail : Chunk t t (p+UInt64.ofNat i) n (List.replicate n 0) :=
    ⟨List.length_replicate,⟨filled.keep src (.inl (by omega)),fun _ _ => rfl,rfl⟩,rfl⟩
  exact filled.join tail rfl (by omega)

theorem beginRecord (s : SvmState) (p tag : Ptr) (bump : UInt8) (fit : p.toNat+10 ≤ 2^64) :
    Chunk s (((s.writeU64 p tag).writeU8 (p+8) 7).writeU8 (p+9) bump) p 10
      (encode 8 tag.toNat ++ [7,bump]) := by
  have w := FundChunk.word s p tag (by omega)
  have v := w.join (FundChunk.byte _ (p+8) 7) rfl (by omega)
  have h := v.join (FundChunk.byte _ (p+9) bump) rfl (by omega)
  rw [List.append_assoc] at h
  exact h

theorem record (key : BytesAt s (keyPtr m) (asBytes ma.account.key))
    (before : (keyPtr m).toNat+32 ≤ (dataPtr y).toNat)
    (fresh : BytesAt s (dataPtr y) (List.replicate 390 0))
    (sign : BytesAt s ix msg) (wide : 16 ≤ msg.length)
    (after : (dataPtr y).toNat+390 ≤ ix.toNat) (bump : UInt8) :
    ∃ t, OrderStart.write m y ix bump s = .ok () t ∧
      Chunk s t (dataPtr y) 390 (created ma msg bump) := by
  have bound := ix.toNat_lt
  have h := beginRecord s (dataPtr y) 0x68becf5a2b41977d bump (by omega)
  obtain ⟨t,copy,c⟩ := MakerInitSpan.append h key 32 (width ..) (by decide) (by omega) (.inr before)
  obtain ⟨u,save,d⟩ := MakerInitSpan.field c sign 8 8 wide (by omega)
  refine ⟨u,?_,vacant (i := 50) (n := 340) fresh d (by decide)⟩
  simp only [OrderStart.write,Create.init,Bind.bind,SolanaM.bind,storeU64,rawStoreU64,
    storeU8,rawStoreU8,UInt64.add_zero]
  rw [show UInt64.ofNat 10 = 10 by rfl,show UInt64.ofNat 32 = 32 by rfl] at copy
  rw [copy]
  exact save

end Program.StartWrite
