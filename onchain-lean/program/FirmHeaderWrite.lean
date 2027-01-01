import FirmStamp

namespace Program.FirmHeaderWrite
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage FundChunk
open FirmRule
open MakerInitRule (part)
variable {s t u : SvmState} {b p q clk : Ptr} {i n : Nat} {book : Raw} {x y : Bytes}
    {e : FirmRule.Env} {depth : Ptr} {lo hi : Nat}

open FirmBuild

def repr (e : Env) (book : Raw) (x : Bytes) (lo hi : Nat) :=
  prefixBytes e book x lo hi ++ book.data.drop 187

theorem length (sz : book.data.length = 1750) (wide : 56 ≤ x.length) :
    (prefixBytes e book x lo hi).length = 187 := by
  simp [prefixBytes,head,MakerInitRule.part,Wire.width]
  omega

theorem stored (im : BytesAt s b book.data) (sz : book.data.length = 1750)
    (data : BytesAt s p x) (wide : 56 ≤ x.length) (apart : b.toNat+1750 ≤ p.toNat)
    (fit : room book false) (below : clk.toNat+40 ≤ b.toNat)
    (slot : s.readU64 clk = e.slot) (time : s.readU64 (clk+32) = e.time)
    (lower : lo < 2^64) (upper : hi < 2^64) :
    ∃ t u, start b p (word book 106) (word book 114) s = .ok () t ∧
      FirmStamp.stamp b p clk (UInt64.ofNat lo) (UInt64.ofNat hi) t = .ok () u ∧
      Chunk s u b 1750 (repr e book x lo hi) := by
  obtain ⟨t,op,c⟩ := FirmBuild.run im sz data wide apart fit
  obtain ⟨u,save,d⟩ := FirmStamp.run c data wide apart below slot time lower upper
  have put := StoreImage.put (t := u) im 0 (prefixBytes e book x lo hi) (by rw [d.len,sz];decide)
    (by rw [d.len];decide) (by simpa [Output.Span] using d.write.data.data) (by simpa using d.write.frame) d.write.quiet
  have len := (overwrite book.data _ 0
    (by rw [d.len,sz];decide : 0+(prefixBytes e book x lo hi).length ≤ book.data.length)).1
  simp only [Wire.put,List.take_zero,List.nil_append,Nat.zero_add,d.len] at put len
  exact ⟨t,u,op,save,len.trans sz,put,d.level⟩

end Program.FirmHeaderWrite
