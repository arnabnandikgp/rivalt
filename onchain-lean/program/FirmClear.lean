import FirmEraseRange

namespace Program.FirmClear
open Venue Wire
open LeanSVM LeanSVM.Verify OwnerImage FundChunk
variable {s t u : SvmState} {p q : Ptr} {i n a b : Nat}

open FirmErase FirmEraseRange

theorem eight (room : p.toNat+12*n ≤ 2^64) (cap : n ≤ 128) (idx : i+8 ≤ 128) :
    Clears p n i 8 (FirmInstall.eraseEight p (UInt64.ofNat n) (UInt64.ofNat i)) := by
  have h0 := entry (i := i+0) room cap (by omega)
  have h1 := entry (i := i+1) room cap (by omega)
  have h2 := entry (i := i+2) room cap (by omega)
  have h3 := entry (i := i+3) room cap (by omega)
  have h4 := entry (i := i+4) room cap (by omega)
  have h5 := entry (i := i+5) room cap (by omega)
  have h6 := entry (i := i+6) room cap (by omega)
  have h7 := entry (i := i+7) room cap (by omega)
  have full := chain room (by decide) h0 (
    chain room (by decide) h1 (
    chain room (by decide) h2 (
    chain room (by decide) h3 (
    chain room (by decide) h4 (
    chain room (by decide) h5 (
    chain room (by decide) h6 (h7)))))))
  simp only [UInt64.ofNat_add] at full
  exact full

theorem side (room : p.toNat+12*n ≤ 2^64) (cap : n ≤ 128) (idx : i+64 ≤ 128) :
    Clears p n i 64 (FirmInstall.eraseSide p (UInt64.ofNat n) (UInt64.ofNat i)) := by
  have h0 := eight (i := i+0) room cap (by omega)
  have h1 := eight (i := i+8) room cap (by omega)
  have h2 := eight (i := i+16) room cap (by omega)
  have h3 := eight (i := i+24) room cap (by omega)
  have h4 := eight (i := i+32) room cap (by omega)
  have h5 := eight (i := i+40) room cap (by omega)
  have h6 := eight (i := i+48) room cap (by omega)
  have h7 := eight (i := i+56) room cap (by omega)
  have full := chain room (by decide) h0 (
    chain room (by decide) h1 (
    chain room (by decide) h2 (
    chain room (by decide) h3 (
    chain room (by decide) h4 (
    chain room (by decide) h5 (
    chain room (by decide) h6 (h7)))))))
  simp only [UInt64.ofNat_add] at full
  exact full

theorem exact (s : SvmState) (room : p.toNat+12*n ≤ 2^64) (cap : n ≤ 128) (pos : 0 < n) :
    ∃ t, FirmInstall.clear p (UInt64.ofNat n) s = .ok () t ∧ Zeros s t p (12*n) := by
  have full : Clears p n 0 128 (FirmInstall.clear p (UInt64.ofNat n)) :=
    chain room (by decide : 0 < 64) (side room cap (by decide)) (side room cap (by decide))
  obtain ⟨t,ok,_,write⟩ := full s
  have effect := write pos
  simp only [loc,Nat.mul_zero,show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,Nat.sub_zero,
    Nat.min_eq_right cap] at effect
  exact ⟨t,ok,effect⟩

end Program.FirmClear
