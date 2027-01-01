import FirmBlock

namespace Program.FirmScan
open Venue Wire
open LeanSVM LeanSVM.Verify OwnerImage MakerRegionInput FirmSurface
variable {x : Bytes} {k i count n : Nat} {s : SvmState}
    {p first stop offset slope previous index family : Ptr}

open FirmWalk FirmSegment
variable {ladder : Bool}

open FirmBlock

theorem block (im : BytesAt s p x) (width : k+12*count ≤ x.length) (cap : count ≤ 64)
    (idx : i+8 ≤ 64) (family : Ptr) :
    Run s (fun v => FirmInstall.block (ptr p k) (UInt64.ofNat count)
      (UInt64.ofNat i) v family) x k count (family == 1) i 8 := by
  have h0 := single (i := i+0) im width cap (by omega) family
  have h1 := single (i := i+1) im width cap (by omega) family
  have h2 := single (i := i+2) im width cap (by omega) family
  have h3 := single (i := i+3) im width cap (by omega) family
  have h4 := single (i := i+4) im width cap (by omega) family
  have h5 := single (i := i+5) im width cap (by omega) family
  have h6 := single (i := i+6) im width cap (by omega) family
  have h7 := single (i := i+7) im width cap (by omega) family
  have full := chain h0 (chain h1 (chain h2 (chain h3 (chain h4 (chain h5 (chain h6 (h7)))))))
  simp only [UInt64.ofNat_add] at full
  exact full

theorem full (im : BytesAt s p x) (width : k+12*count ≤ x.length) (cap : count ≤ 64)
    (family : Ptr) :
    Run s (fun v => FirmInstall.scan (ptr p k) (UInt64.ofNat count)
      0 v family) x k count (family == 1) 0 64 := by
  have h0 := block (i := 0) im width cap (by decide) family
  have h1 := block (i := 8) im width cap (by decide) family
  have h2 := block (i := 16) im width cap (by decide) family
  have h3 := block (i := 24) im width cap (by decide) family
  have h4 := block (i := 32) im width cap (by decide) family
  have h5 := block (i := 40) im width cap (by decide) family
  have h6 := block (i := 48) im width cap (by decide) family
  have h7 := block (i := 56) im width cap (by decide) family
  have full := chain h0 (chain h1 (chain h2 (chain h3 (chain h4 (chain h5 (chain h6 (h7)))))))
  exact full

theorem complete (im : BytesAt s p x) (width : k+12*count ≤ x.length) (cap : count ≤ 64)
    (family : Ptr) :
    let op := FirmInstall.scan (ptr p k) (UInt64.ofNat count) 0 0 family s
    let spec := scan (family == 1) 0 0 (FirmDecode.side x k count)
    (spec = none ∧ op = .err 6014 s) ∨ ∃ w : Ptr, spec = some w.toNat ∧ op = .ok w s := by
  have h := full im width cap family 0
  dsimp only at h
  rw [show (0 : Ptr).toNat = 0 by rfl,exactSide cap] at h
  exact h

end Program.FirmScan
