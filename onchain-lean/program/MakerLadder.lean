import MakerLadderStep

namespace Program.MakerLadder
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerShape
variable {x : Bytes} {k i base count : Nat} {s t : SvmState}
    {p first stop amount slope previous index size lastPrice : Ptr}

open MakerRegionInput MakerRegionRule MakerLadderStep

theorem unroll : MakerCurve.ladder p size =
    (do
      SolanaM.require (size <= 8) 6004
      run p size 0 0 8 : SolanaM Unit) := by rfl

theorem all : Ladder x k count ↔ count ≤ 8 ∧ Range x k count 0 8 := by
  simp [Ladder,Range,ValidAt]

theorem complete (im : BytesAt s p x) (width : k+192 ≤ x.length) (size : Ptr) :
    Checked s (MakerCurve.ladder (ptr p k) size s) (Ladder x k size.toNat) := by
  rw [unroll,all]
  by_cases cap : size.toNat ≤ 8
  · have guard : SolanaM.require (decide (size ≤ 8)) 6004 s = .ok () s :=
      (require_ok_iff ..).mpr ⟨decide_eq_true (UInt64.le_iff_toNat_le.mpr cap),rfl⟩
    rw [MakerClock.bind guard]
    have ok := checked (i := 0) (previous := 0) im width cap 8 (by decide) (fun _ => rfl)
    rw [UInt64.ofNat_toNat] at ok
    exact ok.imp (fun yes => ⟨⟨cap,yes.1⟩,yes.2⟩) (fun no => ⟨fun good => no.1 good.2,no.2⟩)
  · have no : ¬ size ≤ 8 := fun h => cap (UInt64.le_iff_toNat_le.mp h)
    refine .inr ⟨fun h => cap h.1,?_⟩
    rw [decide_eq_false no]
    rfl

end Program.MakerLadder
