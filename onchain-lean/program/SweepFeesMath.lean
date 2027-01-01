import SweepFeesRule
import LaneEndSigns

namespace Program.SweepFeesMath
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open LaneEndSigns (wordNat)

theorem plus {x y : Ptr} (fit : x.toNat+y.toNat < 2^64) :
    (x+y).toNat = x.toNat+y.toNat := by
  rw [UInt64.toNat_add,Nat.mod_eq_of_lt fit]

theorem minus {x y : Ptr} (fit : y.toNat ≤ x.toNat) :
    (x-y).toNat = x.toNat-y.toNat :=
  UInt64.toNat_sub_of_le x y (UInt64.le_iff_toNat_le.mpr fit)

theorem sum (x y : Ptr) :
    SweepFees.add x y s = if x.toNat+y.toNat < 2^64 then .ok (x+y) s else .err 6010 s := by
  have high : x ≤ 0xffffffffffffffff := UInt64.le_iff_toNat_le.mpr
    (by have := x.toNat_lt;change _ ≤ 18446744073709551615;omega)
  have fits : y ≤ 0xffffffffffffffff-x ↔ x.toNat+y.toNat < 2^64 := by
    rw [UInt64.le_iff_toNat_le,UInt64.toNat_sub_of_le _ _ high,
      show (0xffffffffffffffff:Ptr).toNat = 18446744073709551615 by rfl]
    have := x.toNat_lt
    omega
  simp only [SweepFees.add,Bind.bind,SolanaM.bind,SolanaM.require,decide_eq_true_eq,fits]
  by_cases h : x.toNat+y.toNat < 2^64 <;> simp only [h,ite_true,ite_false] <;> rfl

theorem totalGuard (x y z : Ptr) :
    (x <= Cash.cap && y <= Cash.cap-x && z <= Cash.cap-x-y) = true ↔
      x.toNat+y.toNat+z.toNat ≤ cap := by
  have bound : Cash.cap.toNat = cap := rfl
  simp only [Bool.and_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le,bound]
  by_cases ok : x.toNat ≤ cap
  · have left : (Cash.cap-x).toNat = cap-x.toNat := by rw [minus (by rw [bound];exact ok),bound]
    rw [left]
    by_cases middle : y.toNat ≤ cap-x.toNat
    · rw [minus (by rw [left];exact middle),left]
      omega
    · omega
  · omega

def pooled (b : Bundle) := word b.l.raw 44 + word b.l.raw 52 + word b.l.raw 60

theorem total (im : BytesAt s p b.l.raw.data) (wide : 76 ≤ b.l.raw.data.length) :
    SweepFees.total p s = if allocated b ≤ cap then .ok (pooled b) s else .err 6013 s := by
  have a : s.readU64 (p+44) = word b.l.raw 44 := OwnerRead.wordAt im 44 (by omega)
  have f : s.readU64 (p+52) = word b.l.raw 52 := OwnerRead.wordAt im 52 (by omega)
  have r : s.readU64 (p+60) = word b.l.raw 60 := OwnerRead.wordAt im 60 (by omega)
  simp only [SweepFees.total,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,a,f,r,SolanaM.require,
    totalGuard,wordNat,allocated,active,posted,settled]
  by_cases h : allocated b ≤ cap
  · unfold allocated active posted settled at h
    simp only [h,ite_true];rfl
  · unfold allocated active posted settled at h
    simp only [h,ite_false];rfl

theorem pooledNat (ok : allocated b ≤ cap) : (pooled b).toNat = allocated b := by
  unfold pooled
  unfold allocated active posted settled cap at ok
  have left := plus (x:=word b.l.raw 44) (y:=word b.l.raw 52) (by rw [wordNat,wordNat];omega)
  rw [plus (by rw [left,wordNat,wordNat,wordNat];omega),left,wordNat,wordNat,wordNat]

abbrev before (b : Bundle) :=
  atoms b = 0 ∨ atoms b ≤ cap ∧ carry b < 4 ∧ payout b < 2^64 ∧
    protocol b+retained b < 2^64 ∧ allocated b ≤ cap ∧ atoms b ≤ active b

abbrev able (b : Bundle) :=
  0 < payout b ∧ allocated b ≤ cap ∧ allocated b ≤ source b ∧ funded b ≤ physical b ∧
    carry b < 4 ∧ payout b ≤ posted b+atoms b ∧ funded b+payout b ≤ cap

theorem stages : accounting b ↔ before b ∧ able b := by
  have lim : protocol b < 2^64 := by unfold protocol;rw [←wordNat];exact UInt64.toNat_lt _
  unfold accounting before able
  unfold allocated cap retained share units
  omega

theorem fit (ok : accounting b) :
    payout b < 2^64 ∧ payout b ≤ source b ∧ posted b+atoms b ≤ cap ∧ atoms b < 2^64 := by
  unfold accounting allocated cap at ok
  unfold cap
  omega

theorem amountNat (ok : accounting b) : (amount b).toNat = payout b := by
  rw [amount,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (fit ok).1]

structure Split (b : Bundle) (n : Ptr) : Prop where
  parts : (n+(byte b.f.raw 60).toUInt64).toNat = units b
  insurance : ((n+(byte b.f.raw 60).toUInt64)/4).toNat = share b
  withholding : (n-(n+(byte b.f.raw 60).toUInt64)/4).toNat = retained b
  residue : ((n+(byte b.f.raw 60).toUInt64)%4).toUInt8 = UInt8.ofNat (fraction b)

theorem split (eq : n.toNat = atoms b) (ok : atoms b ≤ cap) (low : carry b < 4) :
    Split b n := by
  let u := n+(byte b.f.raw 60).toUInt64
  have part : u.toNat = units b := by
    have add : n.toNat + (byte b.f.raw 60).toUInt64.toNat < 2^64 := by
      rw [eq,UInt8.toNat_toUInt64]
      unfold cap at ok
      unfold carry at low
      omega
    rw [show u = n+(byte b.f.raw 60).toUInt64 by rfl,plus add,eq,UInt8.toNat_toUInt64]
  have ins : (u/4).toNat = share b := by rw [UInt64.toNat_div,part];rfl
  have le : (u/4).toNat ≤ n.toNat := by rw [eq,ins,share,units];omega
  refine ⟨part,ins,?_,?_⟩
  · rw [minus le,ins,eq]
  · change (u%4).toUInt8 = _
    rw [←UInt8.toNat_inj,UInt64.toNat_toUInt8,UInt64.toNat_mod,part]
    rfl

theorem carrySplit (ok : accounting b) :
    retained b + share b = atoms b ∧ 4*share b + fraction b = atoms b + carry b ∧
    fraction b < 4 ∧ payout b = accrued b + share b := by
  have small := ok.2.2.1
  unfold payout retained share fraction units
  omega

end Program.SweepFeesMath
