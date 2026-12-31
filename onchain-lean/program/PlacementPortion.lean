import PlacementWords

namespace Program.PlacementPortion
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideMemory (value Fits Stored)
open WideDivide (pack)
open Portfolio (quantum)
open CollectSequence (bind)
variable {s : SvmState} {p b closed old : Ptr} {v : Int}

def numerator (v : Int) (k : Nat) := v.natAbs / 1000000 * k

def allocated (v : Int) (k n : Nat) (short : Bool) : Int :=
  let x := numerator v k
  let m : Int := (x / n : Nat)
  (if short then -m else m + if x % n = 0 then 0 else 1) * quantum

theorem upper (bound : v.natAbs ≤ 10^29) (k : Nat) (size : k ≤ 10^8) (n : Nat) :
    numerator v k < 2^128 ∧ numerator v k / n < 2^127 := by
  have lim := Nat.mul_le_mul (by omega : v.natAbs / 1000000 ≤ 10^23) size
  have := Nat.div_le_self (numerator v k) n
  unfold numerator at *
  omega

theorem run (fit : Fits p) (basis : FundSigned.signed (value s b) = v)
    (bound : v.natAbs ≤ 10^29) (size : closed.toNat ≤ 10^8)
    (live : 0 < old.toNat) (cap : old.toNat ≤ 10^8) (short : Bool) :
    WideOperation.Writes s (PlacementDivision.portion p b closed old short) p
      (pack (allocated v closed.toNat old.toNat short)) := by
  obtain ⟨lim,small⟩ := upper bound _ size old.toNat
  obtain ⟨u,a,abs⟩ := FundSigned.absolute s fit b
  rw [basis] at abs
  obtain ⟨_,t,d,_,div⟩ := PlacementWords.run (d:=1000000) u fit (by decide) (by decide)
  rw [abs.eq,show (1000000:Ptr).toNat = 1000000 by rfl] at div
  obtain ⟨w,e,mul⟩ := WideOperation.times t fit p closed
  rw [div.eq,← numerator,Nat.mod_eq_of_lt lim] at mul
  obtain ⟨r,y,f,rem,quot⟩ := PlacementWords.run w fit live (by omega)
  rw [mul.eq] at quot rem
  obtain ⟨z,g,raw⟩ := WideOperation.times y fit p 1000000
  let m := numerator v closed.toNat / old.toNat
  have repr : m = pack (m : Int) := by
    have cap' : (m : Int) < 2^128 := Int.ofNat_lt.mpr (show m < 2^128 by unfold m;omega)
    rw [pack,Int.emod_eq_of_lt (Int.natCast_nonneg _) cap',Int.toNat_natCast]
  have eq : value y p = pack (m : Int) := quot.eq.trans repr
  rw [eq,FundSigned.product,show ((1000000:Ptr).toNat : Int) = quantum by rfl] at raw
  have all := (((abs.append div).append mul).append quot).append raw
  rw [WideOperation.Writes,PlacementDivision.portion,bind a,bind d,bind e,bind f,bind g]
  cases short
  case true =>
    obtain ⟨last,op,out⟩ := WideOperation.negate z fit p
    rw [raw.eq,CollectAmounts.opposite,← Int.neg_mul] at out
    exact ⟨last,op,all.append out⟩
  case false =>
    have zero : r = 0 ↔ numerator v closed.toNat % old.toNat = 0 := by
      rw [← rem,← UInt64.toNat_inj];rfl
    simp only [allocated,bne_iff_ne,ne_eq,zero,Bool.false_eq_true,ite_false]
    by_cases even : numerator v closed.toNat % old.toNat = 0
    · rw [ite_eq_right (fun h => h even),ite_eq_left even,Int.add_zero]
      exact ⟨z,rfl,all⟩
    · rw [ite_eq_left even,ite_eq_right even]
      obtain ⟨last,op,out⟩ := PlacementWords.carry z 1000000 fit
      have quantumWord : (1000000:Ptr).toNat = pack quantum := by decide
      rw [raw.eq,quantumWord,FundSigned.sum] at out
      rw [Int.add_mul,Int.one_mul]
      exact ⟨last,op,all.append out⟩

end Program.PlacementPortion
