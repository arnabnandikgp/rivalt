import FirmEvaluate

namespace Program.FirmStructural
open Venue Wire
open LeanSVM LeanSVM.Verify OwnerImage FirmDecode MakerRegionInput
variable {s : SvmState} {p len b : Ptr} {x : Bytes}

open FirmCounts

open FirmLengths (ready values)
open FirmKind (family)
open FirmSurface (scan)

open FirmEvaluate

def suffix (b p total expected depth lo hi : Ptr) : SolanaM Unit := do
  FirmInstall.finish b p total expected lo hi
  storeU64 b 122 depth

variable {expected depth : Ptr}

theorem complete (im : BytesAt s p x) (lenEq : len.toNat = x.length) :
    FirmInstall.replace b p len expected depth s =
      if ready x then
        run s (suffix b p (UInt64.ofNat (56+size (x.drop 56))) expected depth)
          (readBounds (x.drop 56))
      else .err Err.invalidInstructionData s := by
  rw [FirmInstall.replace]
  have lengths := FirmLengths.decode im lenEq
  by_cases fit : ready x
  · rw [ite_eq_left fit] at lengths ⊢
    rw [plan im fit]
    by_cases cap : sizes (x.drop 56)
    · rw [ite_eq_left cap] at lengths
      rw [MakerClock.bind lengths]
      have head := FirmKind.machine p s
      cases test : FirmKind.ok s p
      · rw [test] at head
        rw [stop head,ite_eq_right (by simp)]
        rfl
      · rw [test] at head
        rw [MakerClock.bind (show FirmInstall.kind p s = .ok (family s p) s from head),
          ite_eq_left ⟨cap,rfl⟩,← (values im fit).2.2.1,UInt64.ofNat_toNat]
        simp only [FirmLengths.wordThen,UInt64.add_zero]
        exact FirmEvaluate.complete im fit cap (suffix b p (total s p) expected depth)
    · rw [ite_eq_right cap] at lengths
      rw [stop lengths,ite_eq_right (fun h => cap h.1)]
      rfl
  · rw [ite_eq_right fit] at lengths ⊢
    exact stop lengths _

end Program.FirmStructural
