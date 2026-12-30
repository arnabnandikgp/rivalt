import FundPremium

namespace Program.FundSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage WideMemory Epoch OwnerEvents FundDepth FundSpec WideDivide

def signed (v : Nat) : Int := if v < 2^127 then v else (v : Int)-2^128

theorem pair (lo hi : UInt64) : signed (WideValue.join lo hi) = ActivateProof.pair lo hi := by
  have l := lo.toNat_lt
  have h := hi.toNat_lt
  simp only [signed,WideValue.join,ActivateProof.pair]
  have top : lo.toNat + 2^64*hi.toNat < 2^127 ↔ hi.toNat < 2^63 := by omega
  simp only [top,Int.natCast_add,Int.natCast_mul,Int.natCast_pow]
  rfl

theorem decode {s : SvmState} {p : Ptr} {xs : Bytes} (b : BytesAt s p xs)
    (i : Nat) (room : i+16 ≤ xs.length) :
    signed (value s (p+UInt64.ofNat i)) = RiskWire.signed xs i 16 := by
  rw [ActivateBounds.signed b i room,UInt64.ofNat_add,← UInt64.add_assoc]
  exact pair _ _

theorem bounded (s : SvmState) (p : Ptr) :
    Fund.bounded p s = .ok (decide ((signed (value s p)).natAbs ≤ 10^21)) s := by
  simp only [Fund.bounded,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero,Pure.pure,SolanaM.pure,
    SvmStep.ok.injEq,and_true,value,pair]
  apply Bool.eq_iff_iff.mpr
  rw [ActivateProof.index,decide_eq_true_eq]
  omega

theorem absolute (s : SvmState) {p : Ptr} (fit : Fits p) (a : Ptr) :
    WideOperation.Writes s (Wide.abs p a) p (signed (value s a)).natAbs := by
  have small := size s a
  have eq : (if 2^127 ≤ value s a then 2^128-value s a else value s a) =
      (signed (value s a)).natAbs := by unfold signed;split <;> split <;> omega
  rw [← eq]
  exact WideOperation.abs s fit a

theorem valid (v : Nat) (h : v < 2^128) : pack (signed v) = v := by
  unfold pack signed
  split <;> omega

theorem representable (x : Int) (h : x.natAbs < 2^127) : signed (pack x) = x := by
  unfold pack signed
  split <;> omega

theorem cast (x : Int) : (pack x : Int) = x % 2^128 := by unfold pack;omega

theorem product (x : Int) (k : Nat) :
    (pack x * k) % 2^128 = pack (x*k) := by
  apply Int.ofNat_inj.mp
  rw [Int.natCast_emod,Int.natCast_mul,cast,cast,Int.natCast_pow]
  change (x % 2^128 * (k : Int)) % 2^128 = (x*k) % 2^128
  rw [Int.mul_emod,Int.emod_emod,← Int.mul_emod]

theorem sum (x y : Int) : (pack x + pack y) % 2^128 = pack (x+y) := by
  apply Int.ofNat_inj.mp
  rw [Int.natCast_emod,Int.natCast_add,cast,cast,cast,Int.natCast_pow]
  exact (Int.add_emod _ _ _).symm

end Program.FundSigned
