import FirmRegion

namespace Program.FirmBlock
open Venue Wire
open LeanSVM LeanSVM.Verify OwnerImage MakerRegionInput FirmSurface
variable {x : Bytes} {k i count n : Nat} {s : SvmState}
    {p first stop offset slope previous index family : Ptr}

open FirmWalk FirmSegment
variable {ladder : Bool}

def Run (s : SvmState) (act : Ptr → SolanaM Ptr) (x : Bytes) (k count : Nat)
    (ladder : Bool) (i n : Nat) :=
  Matches s act (fun v => walk x k count ladder i v n)

theorem single (im : BytesAt s p x) (width : k+12*count ≤ x.length) (cap : count ≤ 64)
    (idx : i < 64) (family : Ptr) :
    Run s (fun v => FirmInstall.segment (ptr p k) (UInt64.ofNat count)
      (UInt64.ofNat i) v family) x k count (family == 1) i 1 := by
  have lt : UInt64.ofNat i < UInt64.ofNat count ↔ i < count := by
    rw [UInt64.lt_iff_toNat_lt,UInt64.toNat_ofNat',UInt64.toNat_ofNat',
      Nat.mod_eq_of_lt (by omega),Nat.mod_eq_of_lt (by omega)]
  intro v
  dsimp only
  by_cases used : i < count
  · have ⟨good,exactPrice⟩ := FirmRegion.rule im width cap used v family
    rw [load (lt.mpr used),walk,next,ite_eq_left used]
    cases h : (cell s (ptr p k) (UInt64.ofNat i) v family).1
    · refine .inl ⟨?_,rfl⟩
      simp only [ite_eq_right (mt good.mpr (by simp [h]))]
      rfl
    · refine .inr ⟨(cell s (ptr p k) (UInt64.ofNat i) v family).2,?_,rfl⟩
      rw [exactPrice h]
      simp only [ite_eq_left (good.mp h)]
      rfl
  · have unused := UInt64.not_lt.mp (mt lt.mp used)
    exact .inr ⟨v, padding (by omega),by rw [FirmInstall.segment,ite_eq_left unused];rfl⟩

theorem chain {op after : Ptr → SolanaM Ptr} {a b : Nat}
    (left : Run s op x k count ladder i a)
    (right : Run s after x k count ladder (i+a) b) :
    Run s (fun v => op v >>= after) x k count ladder i (a+b) := by
  intro v
  dsimp only
  rw [FirmWalk.join]
  rcases left v with ⟨no,err⟩|⟨w,yes,ok⟩
  · dsimp only at no
    rw [no]
    exact .inl ⟨rfl,by simp only [Bind.bind,SolanaM.bind,err]⟩
  · dsimp only at yes
    rw [yes,MakerClock.bind ok]
    exact right w

end Program.FirmBlock
