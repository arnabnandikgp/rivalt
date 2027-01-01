import MakerRegionInput
import MakerQuoteSlice

namespace Program.MakerQuoteRegion
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerRegionInput (ptr inputs)
open MakerRegionStep (initial baseWord)
open MakerQuoteSlice (sum atPoint)
variable {x : Bytes} {k i c : Nat} {s : SvmState} {p q index : Ptr}

theorem area : MakerQuoteMath.area p index q s =
    let r := baseWord p index
    .ok (sum (initial s p index) (s.readU64 r) (s.readU64 (r+8)) (s.readU64 (r+16)) q) s := by
  simp only [MakerQuoteMath.area,sum,initial,baseWord,Bind.bind,SolanaM.bind,
    loadU64,rawLoadU64,UInt64.add_zero,Pure.pure]
  split <;> simp only [SolanaM.bind,SolanaM.pure,rawLoadU64] <;> split <;> first | rfl | (split <;> rfl)

theorem point : MakerQuoteMath.point p index q s =
    let r := baseWord p index
    .ok (atPoint (initial s p index) (s.readU64 r) (s.readU64 (r+8)) (s.readU64 (r+16)) q) s := by
  simp only [MakerQuoteMath.point,atPoint,initial,baseWord,Bind.bind,SolanaM.bind,
    loadU64,rawLoadU64,UInt64.add_zero,Pure.pure]
  split
  · rfl
  · split <;> simp only [SolanaM.bind,SolanaM.pure,rawLoadU64] <;> split <;> rfl

theorem read (im : BytesAt s p x) (width : k+192 ≤ x.length)
    (lad : MakerShape.Ladder x k c) (idx : i < 8) (q : Ptr) :
    MakerQuoteMath.area (ptr p k) (UInt64.ofNat i) q s =
        .ok (UInt64.ofNat (MakerQuoteRule.area x k q.toNat i)) s ∧
    MakerQuoteMath.point (ptr p k) (UInt64.ofNat i) q s =
        .ok (UInt64.ofNat (MakerQuoteArea.point x k q.toNat i)) s := by
  have fields := inputs im width (count := 0) (previous := 0) (by decide) idx (by omega)
  have val := MakerQuoteSlice.interval lad idx fields.start fields.endAt fields.offset fields.rate q
  have num := congrArg UInt64.ofNat val
  rw [UInt64.ofNat_toNat] at num
  rw [area,point]
  exact ⟨congrArg (fun y => SvmStep.ok y s) num,
    congrArg (fun y => SvmStep.ok y s)
      (MakerQuoteSlice.marginal fields.start fields.endAt fields.offset fields.rate q)⟩

end Program.MakerQuoteRegion
