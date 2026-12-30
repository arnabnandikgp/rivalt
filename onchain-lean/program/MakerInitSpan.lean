import MakerConfigure
import FundChunk
import MakerInitImage

namespace Program.MakerInitSpan
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open FundChunk (Chunk)
open Governance (asBytes)
variable {p q : Ptr} {xs ys : Bytes} {i n : Nat}

theorem copy (image : BytesAt s q ys) (n : Ptr) (len : ys.length = n.toNat)
    (room : p.toNat + n.toNat ≤ 2^64)
    (apart : p.toNat + n.toNat ≤ q.toNat ∨ q.toNat + n.toNat ≤ p.toNat) :
    ∃ t, memcpy p q n s = .ok () t ∧ Chunk s t p n.toNat ys := by
  have span : OwnerBytes.Span p q n := ⟨room,by rw [← len];exact image.fits,apart⟩
  refine ⟨_,OwnerBytes.copyStep s p q n span,len,⟨⟨by rw [len];exact room,?_⟩,?_,rfl⟩,rfl⟩
  · intro j hj
    rw [OwnerBytes.inside _ _ _ _ j (by omega),image.data]
  · intro k h
    rw [len] at h
    exact OwnerBytes.outside _ _ _ _ span _ h

theorem append (c : Chunk s t p i xs) (image : BytesAt s q ys) (n : Nat)
    (len : ys.length = n) (pos : 0 < n) (room : p.toNat+i+n ≤ 2^64)
    (apart : p.toNat+i+n ≤ q.toNat ∨ q.toNat+n ≤ p.toNat) :
    ∃ u, memcpy (p+UInt64.ofNat i) q (UInt64.ofNat n) t = .ok () u ∧
      Chunk s u p (i+n) (xs ++ ys) := by
  have small : (UInt64.ofNat n).toNat = n := by
    have := p.toNat_lt
    have := q.toNat_lt
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have addr : (p+UInt64.ofNat i).toNat = p.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  have src := c.keep image (by omega)
  obtain ⟨u,op,done⟩ := copy (p := p+UInt64.ofNat i) src (UInt64.ofNat n)
    (len.trans small.symm) (by omega) (by omega)
  rw [small] at done
  exact ⟨_,op,c.join done rfl (by omega)⟩

theorem field (c : Chunk s t p i xs) (image : BytesAt s ix msg) (off n : Nat)
    (fit : off+n ≤ msg.length) (room : p.toNat+i+n ≤ ix.toNat) (pos : 0 < n := by decide) :
    ∃ u, memcpy (p+UInt64.ofNat i) (ix+UInt64.ofNat off) (UInt64.ofNat n) t = .ok () u ∧
      Chunk s u p (i+n) (xs ++ part msg off n) := by
  have bound := image.fits
  have addr : (ix+UInt64.ofNat off).toNat = ix.toNat+off := u64_add_ofNat_toNat_noWrap (by omega)
  exact append c (FundChunk.part image off n fit pos) n (by simp;omega) pos (by omega)
    (.inl (by omega))

theorem header (s : SvmState) (tag : Ptr) (bump : UInt8) (fit : p.toNat+10 ≤ 2^64) :
    Chunk s (((s.writeU64 p tag).writeU8 (p+8) 1).writeU8 (p+9) bump) p 10
      (encode 8 tag.toNat ++ [1,bump]) := by
  have w := FundChunk.word s p tag (by omega)
  have v := w.join (FundChunk.byte _ (p+8) 1) rfl (by omega)
  have h := v.join (FundChunk.byte _ (p+9) bump) rfl (by omega)
  rw [List.append_assoc] at h
  exact h

end Program.MakerInitSpan
