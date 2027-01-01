import FirmSuffix

namespace Program.FirmImage
open Venue Wire
open CashAccounts CashWire FirmRule FirmReplace
open MakerInitRule (part)
variable {e : Env} {book out : Raw} {x : Bytes} {depth expected : UInt64} {lo hi : Nat}

structure Fields (e : Env) (book out : Raw) (x : Bytes) (depth : UInt64) (lo hi : Nat) : Prop where
  fixed : part out.data 0 74 = book.data.take 74
  updater : part out.data 74 32 = x.take 32
  generation : part out.data 106 8 = encode 8 ((word book 106).toNat+1)
  sequence : part out.data 114 8 = encode 8 ((word book 114).toNat+1)
  epoch : part out.data 122 8 = encode 8 depth.toNat
  anchor : part out.data 130 8 = part x 32 8
  lower : part out.data 138 8 = encode 8 lo
  upper : part out.data 146 8 = encode 8 hi
  slot : part out.data 154 8 = encode 8 e.slot.toNat
  time : part out.data 162 8 = encode 8 e.time.toNat
  expiry : part out.data 170 16 = part x 40 16
  active : part out.data 186 1 = [1]
  suffix : out.data.drop 187 = payload (book.data.drop 187) (x.drop 56)

theorem step {data a rest : Bytes} {i n : Nat}
    (split : data.drop i = a ++ rest) (size : a.length = n) :
    part data i n = a ∧ data.drop (i+n) = rest := by
  rw [part,split,List.take_left' size,← List.drop_drop,split,List.drop_left' size]
  exact ⟨rfl,rfl⟩

theorem fields (len : book.data.length = 1750) (widthX : 56 ≤ x.length) :
    Fields e book (image e book x depth lo hi) x depth lo hi := by
  have tail0 : (image e book x depth lo hi).data.drop 0 =
      book.data.take 74 ++ x.take 32 ++ encode 8 ((word book 106).toNat+1) ++
      encode 8 ((word book 114).toNat+1) ++ encode 8 depth.toNat ++ part x 32 8 ++
      encode 8 lo ++ encode 8 hi ++ encode 8 e.slot.toNat ++ encode 8 e.time.toNat ++
      part x 40 16 ++ [1] ++ payload (book.data.drop 187) (x.drop 56) := rfl
  simp only [List.append_assoc] at tail0
  obtain ⟨fixed,tail74⟩ := step tail0 (n := 74) (by simp;omega)
  obtain ⟨updater,tail106⟩ := step tail74 (n := 32) (by simp;omega)
  obtain ⟨generation,tail114⟩ := step tail106 (n := 8) (width ..)
  obtain ⟨sequence,tail122⟩ := step tail114 (n := 8) (width ..)
  obtain ⟨epoch,tail130⟩ := step tail122 (n := 8) (width ..)
  obtain ⟨anchor,tail138⟩ := step tail130 (n := 8) (by simp [part];omega)
  obtain ⟨lower,tail146⟩ := step tail138 (n := 8) (width ..)
  obtain ⟨upper,tail154⟩ := step tail146 (n := 8) (width ..)
  obtain ⟨slot,tail162⟩ := step tail154 (n := 8) (width ..)
  obtain ⟨time,tail170⟩ := step tail162 (n := 8) (width ..)
  obtain ⟨expiry,tail186⟩ := step tail170 (n := 16) (by simp [part];omega)
  obtain ⟨active,tail187⟩ := step tail186 (n := 1) (rfl)
  exact ⟨fixed,updater,generation,sequence,epoch,anchor,lower,upper,slot,time,expiry,active,tail187⟩

end Program.FirmImage
