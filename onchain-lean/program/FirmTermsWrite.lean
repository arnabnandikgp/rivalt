import FirmScrub

namespace Program.FirmTermsWrite
open Venue Wire
open LeanSVM LeanSVM.Verify OwnerImage FundChunk
variable {s t u : SvmState} {p q : Ptr} {i n a b : Nat}

open FirmDecode MakerRegionInput
variable {book x y : Bytes} {len prior : Ptr}

open FirmScrub FirmReplace

theorem stored (im : BytesAt s p book) (width : book.length = 1750)
    (data : BytesAt s (q+56) x) (fit : size x ≤ x.length)
    (new : size x ≤ 1563) (old : size (book.drop 187) ≤ 1563)
    (apart : p.toNat+1750 ≤ (q+56).toNat) :
    ∃ t, FirmInstall.terms p q (UInt64.ofNat (size x)) s = .ok () t ∧
      Chunk s t p 1750 (book.take 187 ++ payload (book.drop 187) x) := by
  rw [FirmPrior.checked im width old]
  obtain ⟨t,run,c⟩ := checked data fit new old apart
  have space : 187+(write x (book.drop 187)).length ≤ book.length := by rw [c.len];omega
  have nonempty : 0 < (write x (book.drop 187)).length := by
    rw [c.len]
    have h : 27 ≤ size x := by unfold size;omega
    omega
  have put := StoreImage.put im 187 _ space nonempty c.write.data.data c.write.frame c.write.quiet
  have lengthEq := (overwrite book _ 187 space).1.trans width
  have eq : Wire.put book 187 (write x (book.drop 187)) =
      book.take 187 ++ payload (book.drop 187) x := by
    rw [Wire.put,c.len,payload,write,List.drop_drop,Nat.max_comm (size x)]
    simp only [List.append_assoc]
  rw [eq] at put lengthEq
  exact ⟨t,run,lengthEq,put,c.level⟩

end Program.FirmTermsWrite
