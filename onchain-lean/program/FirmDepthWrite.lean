import FirmHeaderWrite

namespace Program.FirmDepthWrite
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage FundChunk
open FirmRule
open MakerInitRule (part)
variable {s t u : SvmState} {b p q clk : Ptr} {i n : Nat} {book : Raw} {x y : Bytes}
    {e : FirmRule.Env} {depth : Ptr} {lo hi : Nat}

open FirmBuild FirmReplace

def before (e : Env) (book : Raw) (x : Bytes) (lo hi : Nat) :=
  prefixBytes e book x lo hi ++ payload (book.data.drop 187) (x.drop 56)

theorem installed (sz : book.data.length = 1750) (wide : 56 ≤ x.length) :
    write64 (before e book x lo hi) 122 depth = (image e book x depth lo hi).data := by
  let start := book.data.take 74 ++ x.take 32 ++ encode 8 ((word book 106).toNat+1) ++
    encode 8 ((word book 114).toNat+1)
  let tail := part x 32 8 ++ encode 8 lo ++ encode 8 hi ++ encode 8 e.slot.toNat ++
    encode 8 e.time.toNat ++ part x 40 16 ++ [1] ++ payload (book.data.drop 187) (x.drop 56)
  have a : start.length = 122 := by simp [start,Wire.width];omega
  have byteLen : (part book.data 122 8).length = 8 := by simp [MakerInitRule.part];omega
  have both : (start ++ part book.data 122 8).length = 122+8 := by rw [List.length_append,a,byteLen]
  have shape : before e book x lo hi = start ++ part book.data 122 8 ++ tail := by
    simp only [before,prefixBytes,head,start,tail,List.append_assoc]
  rw [write64,Wire.put,shape,Wire.width,List.drop_left' both,List.append_assoc start,List.take_left' a]
  simp only [start,tail,image,List.append_assoc]

theorem write (c : Chunk s t b 1750 (before e book x lo hi))
    (sz : book.data.length = 1750) (wide : 56 ≤ x.length) (depth : Ptr) :
    Chunk s (t.writeU64 (b+122) depth) b 1750 (image e book x depth lo hi).data := by
  have save := FirmWrite.save ⟨c.write,c.len⟩ 122 depth (by decide)
  rw [installed sz wide] at save
  exact ⟨save.2,save.1,c.level⟩

end Program.FirmDepthWrite
