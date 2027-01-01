import MakerInitBook

namespace Program.MakerInitPrice
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open FundChunk (Chunk)
open Governance (asBytes)
variable {p q : Ptr} {xs ys : Bytes} {i n : Nat}

open MakerInitBook (namedHeader named)

theorem freshTail (im : BytesAt s p (List.replicate 82 0)) (c : Chunk s t p 42 xs) :
    Chunk s t p 82 (xs ++ List.replicate 40 0) := by
  have room := im.fits
  rw [List.length_replicate] at room
  have addr : (p+42).toNat = p.toNat+42 := u64_add_ofNat_toNat_noWrap (k:=42) (by omega)
  have src := FundChunk.part im 42 40 (by simp)
  rw [List.drop_replicate,List.take_replicate] at src
  have suffix : BytesAt s (p+42) (List.replicate 40 0) := src
  have tail : Chunk t t (p+42) 40 (List.replicate 40 0) :=
    ⟨List.length_replicate,⟨c.keep suffix (.inl (by omega)),fun _ _ => rfl,rfl⟩,rfl⟩
  exact c.join tail rfl (by omega)

theorem written (key : BytesAt s q (asBytes b.account.key)) (im : BytesAt s p (List.replicate 82 0))
    (before : q.toNat+32 ≤ p.toNat) (pb : UInt8) :
    ∃ t, namedHeader p q 0x4b2724533d7f6b32 pb s = .ok () t ∧ Chunk s t p 82 (priceData b pb) := by
  have bound := im.fits
  rw [List.length_replicate] at bound
  obtain ⟨t,op,c⟩ := named key 0x4b2724533d7f6b32 pb (by omega) before
  exact ⟨t,op,freshTail im c⟩

end Program.MakerInitPrice
