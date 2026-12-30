import FirmTermsWrite

namespace Program.FirmBuild
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage FundChunk
open FirmRule
open MakerInitRule (part)
variable {s t u : SvmState} {b p q clk : Ptr} {i n : Nat} {book : Raw} {x y : Bytes}
    {e : FirmRule.Env} {depth : Ptr} {lo hi : Nat}

def head (book : Raw) (x : Bytes) :=
  book.data.take 74 ++ x.take 32 ++ encode 8 ((word book 106).toNat+1) ++
    encode 8 ((word book 114).toNat+1) ++ part book.data 122 8

def prefixBytes (e : Env) (book : Raw) (x : Bytes) (lo hi : Nat) :=
  head book x ++ part x 32 8 ++ encode 8 lo ++ encode 8 hi ++ encode 8 e.slot.toNat ++
    encode 8 e.time.toNat ++ part x 40 16 ++ [1]

theorem still (im : BytesAt s b x) (sz : x.length = n) : Chunk s s b n x :=
  ⟨sz,⟨im,fun _ _ => rfl,rfl⟩,rfl⟩

theorem push (c : Chunk s t b i y) (cap : b.toNat+1750 ≤ 2^64) (fit : i+8 ≤ 1750)
    (v : Ptr) :
    Chunk s (t.writeU64 (b+UInt64.ofNat i) v) b (i+8) (y ++ encode 8 v.toNat) := by
  have pos : (b+UInt64.ofNat i).toNat = b.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  exact c.join (FundChunk.word _ _ _ (by omega)) rfl (by omega)

def start (b p gen seq : Ptr) : SolanaM Unit := do
  memcpy (b+74) p 32
  storeU64 b 106 (gen+1)
  storeU64 b 114 (seq+1)

theorem run (im : BytesAt s b book.data) (sz : book.data.length = 1750)
    (data : BytesAt s p x) (wide : 56 ≤ x.length) (apart : b.toNat+1750 ≤ p.toNat)
    (fit : room book false) :
    ∃ t, start b p (word book 106) (word book 114) s = .ok () t ∧
      Chunk s t b 130 (head book x) := by
  have cap := im.fits
  rw [sz] at cap
  have first : BytesAt s b (book.data.take 74) := by
    have seg := FundChunk.part im 0 74 (by omega)
    simpa using seg
  have tail := FundChunk.part im 122 8 (by omega)
  have old := still (n := 74) first (by simp;omega)
  obtain ⟨t,op,c⟩ := MakerInitSpan.field old data 0 32 (by omega) (by omega)
  simp only [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at op
  have gen := push c cap (by decide) (word book 106+1)
  have seq := push gen cap (by decide) (word book 114+1)
  simp only [room,Bool.and_eq_true,Bool.false_or,decide_eq_true_eq] at fit
  rw [show (word book 106+1).toNat = _ from u64_add_ofNat_toNat_noWrap (k := 1) fit.2,
    show (word book 114+1).toNat = _ from u64_add_ofNat_toNat_noWrap (k := 1) fit.1] at seq
  have at122 : (b+UInt64.ofNat 122).toNat = b.toNat+122 := u64_add_ofNat_toNat_noWrap (by omega)
  have last := seq.keep tail (.inl (by omega))
  have done := seq.join (still (n := 8) last (by simp;omega)) rfl (by omega)
  refine ⟨_,?_,done⟩
  change memcpy (b+74) p 32 s = .ok () t at op
  rw [start,MakerClock.bind op]
  rfl

end Program.FirmBuild
