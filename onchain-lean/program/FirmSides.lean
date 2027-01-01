import FirmKind

namespace Program.FirmSides
open Venue Wire
open LeanSVM LeanSVM.Verify OwnerImage FirmDecode MakerRegionInput
variable {s : SvmState} {p len b : Ptr} {x : Bytes}

open FirmCounts

open FirmLengths (ready values)
open FirmKind (family)
open FirmSurface (scan)

def bidOp (s : SvmState) (p : Ptr) :=
  FirmInstall.scan (p+79) (first s p) 0 0 (family s p)
def askOp (s : SvmState) (p : Ptr) :=
  FirmInstall.scan (p+location s p+4) (second s p) 0 0 (family s p)

def Result (s : SvmState) (op : SolanaM Ptr) (plan : Option Nat) :=
  (plan = none ∧ op s = .err 6014 s) ∨ ∃ w : Ptr, plan = some w.toNat ∧ op s = .ok w s

theorem both (im : BytesAt s p x) (fit : ready x) (cap : sizes (x.drop 56)) :
    let t := unpack (x.drop 56)
    Result s (bidOp s p) (scan (t.family == 1) 0 0 t.bids) ∧
    Result s (askOp s p) (scan (t.family == 1) 0 0 t.asks) := by
  obtain ⟨l,r,_,wide⟩ := values im fit
  have kind : (family s p == 1) = ((unpack (x.drop 56)).family == 1) := by
    apply Bool.eq_iff_iff.mpr
    simp [← UInt64.toNat_inj,FirmKind.familyEq im wide]
  have left := FirmScan.complete (k := 23) (start im wide)
    (by unfold ready size at fit;omega) cap.2.1 (family s p)
  have right := FirmScan.complete (k := 27+12*bids (x.drop 56)) (start im wide)
    (by unfold ready size at fit;omega) cap.2.2 (family s p)
  have pos : p+location s p+4 = ptr (p+56) (27+12*bids (x.drop 56)) := by
    rw [ptrAsk im wide,show 27+12*bids (x.drop 56) = 23+12*bids (x.drop 56)+4 by omega]
    exact MakerShapeRead.shift _ _ _
  have leftPos : ptr (p+56) 23 = p+79 := by rw [ptr,UInt64.add_assoc];rfl
  have b := congrArg UInt64.ofNat l
  have a := congrArg UInt64.ofNat r
  rw [UInt64.ofNat_toNat] at a b
  simp only [kind,← b,leftPos] at left
  simp only [kind,← a,← pos] at right
  exact ⟨left,right⟩

theorem bounded {rs : List FirmSurface.Segment} {ladder : Bool} {first prev n : Nat}
    (ok : scan ladder first prev rs = some n) (small : prev ≤ 2^59) : n ≤ 2^59 := by
  induction rs generalizing first prev with
  | nil => simp only [scan,Option.some.injEq] at ok;omega
  | cons head rest ih =>
    rw [scan] at ok
    split at ok
    · rename_i test
      obtain ⟨_,hi,_,off,slope,_⟩ := FirmSurface.limits test
      have mul := Nat.mul_le_mul (Nat.le_of_lt slope)
        (show head.stop-1-first ≤ 100000000 by omega)
      apply ih ok
      unfold FirmSurface.last FirmSurface.spread
      omega
    contradiction

theorem sum (bid ask : Ptr) (b : bid.toNat ≤ 2^59) (a : ask.toNat ≤ 2^59) :
    (bid+1+ask ≤ 1000000000 ↔ bid.toNat+1+ask.toNat ≤ 1000000000) ∧
      (bid+1).toNat = bid.toNat+1 := by
  have eq : (bid+1).toNat = bid.toNat+1 := by
    rw [UInt64.toNat_add,show (1:Ptr).toNat = 1 by rfl,Nat.mod_eq_of_lt (by omega)]
  refine ⟨?_,eq⟩
  rw [UInt64.le_iff_toNat_le,UInt64.toNat_add,eq,Nat.mod_eq_of_lt (by omega)]
  rfl

end Program.FirmSides
