import WideMemory

namespace Program.WideOperation
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage WideMemory

/-! All arithmetic operands are loaded before either result word is
written. These specifications therefore also cover in-place use. -/

def Writes (s : SvmState) (op : SolanaM Unit) (p : Ptr) (n : Nat) :=
  ∃ t, op s = .ok () t ∧ Stored s t p n

theorem set (s : SvmState) {p : Ptr} (fit : Fits p) (lo hi : UInt64) :
    Writes s (Wide.set p lo hi) p (WideValue.join lo hi) :=
  ⟨_,WideMemory.set s p lo hi fit⟩

theorem less (s : SvmState) (x y : Ptr) :
    Wide.less x y s = .ok (decide (value s x < value s y)) s := by
  simp only [Wide.less,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero,Pure.pure,SolanaM.pure,
    SvmStep.ok.injEq,and_true]
  apply Bool.eq_iff_iff.mpr
  rw [WideValue.lt,decide_eq_true_eq];rfl

theorem zero (s : SvmState) (x : Ptr) :
    Wide.zero x s = .ok (decide (value s x = 0)) s := by
  simp only [Wide.zero,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero,Pure.pure,SolanaM.pure,
    SvmStep.ok.injEq,and_true]
  apply Bool.eq_iff_iff.mpr
  rw [WideValue.zero,decide_eq_true_eq];rfl

theorem sign (s : SvmState) (x : Ptr) :
    Wide.sign x s = .ok (decide (2^127 ≤ value s x)) s := by
  simp only [Wide.sign,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,Pure.pure,SolanaM.pure,
    SvmStep.ok.injEq,and_true]
  have lo := (s.readU64 x).toNat_lt
  have hi := (s.readU64 (x+8)).toNat_lt
  apply Bool.eq_iff_iff.mpr
  simp only [decide_eq_true_eq,ge_iff_le,UInt64.le_iff_toNat_le,
    show (0x8000000000000000:UInt64).toNat = 2^63 by rfl,value,WideValue.join]
  constructor
  · intro left
    apply decide_eq_true
    omega
  · intro right
    have := of_decide_eq_true right
    omega

theorem add (s : SvmState) {p : Ptr} (fit : Fits p) (x y : Ptr) :
    Writes s (Wide.add p x y) p ((value s x + value s y) % 2^128) := by
  let lo := s.readU64 x
  let hi := s.readU64 (x+8)
  let yl := s.readU64 y
  let yh := s.readU64 (y+8)
  obtain ⟨t,ok,out⟩ := set s fit (lo + yl) (hi + yh + (if lo + yl < lo then 1 else 0))
  rw [WideValue.add lo hi yl yh] at out
  refine ⟨t,?_,out⟩
  simp only [Wide.add,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero]
  exact ok

theorem sub (s : SvmState) {p : Ptr} (fit : Fits p) (x y : Ptr) :
    Writes s (Wide.sub p x y) p ((2^128+value s x-value s y) % 2^128) := by
  let lo := s.readU64 x
  let hi := s.readU64 (x+8)
  let yl := s.readU64 y
  let yh := s.readU64 (y+8)
  obtain ⟨t,ok,out⟩ := set s fit (lo - yl) (hi - yh - (if lo < yl then 1 else 0))
  rw [WideValue.sub lo hi yl yh] at out
  refine ⟨t,?_,out⟩
  simp only [Wide.sub,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero]
  exact ok

theorem negate (s : SvmState) {p : Ptr} (fit : Fits p) (x : Ptr) :
    Writes s (Wide.negate p x) p ((2^128-value s x) % 2^128) := by
  let lo := s.readU64 x
  let hi := s.readU64 (x+8)
  obtain ⟨t,ok,out⟩ := set s fit (0-lo) (0-hi-(if lo == 0 then 0 else 1))
  rw [WideValue.neg lo hi] at out
  refine ⟨t,?_,out⟩
  simp only [Wide.negate,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero]
  exact ok

theorem times (s : SvmState) {p : Ptr} (fit : Fits p) (x k : Ptr) :
    Writes s (Wide.times p x k) p ((value s x*k.toNat) % 2^128) := by
  let lo := s.readU64 x
  let hi := s.readU64 (x+8)
  obtain ⟨t,ok,out⟩ := set s fit (lo*k) (Wide.highProduct lo k + hi*k)
  rw [WideValue.times lo hi k] at out
  refine ⟨t,?_,out⟩
  simp only [Wide.times,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero]
  exact ok

theorem product (s : SvmState) {p : Ptr} (fit : Fits p) (a b : UInt64) :
    Writes s (Wide.product p a b) p (a.toNat*b.toNat) := by
  have eq : WideValue.join (a*b) (Wide.highProduct a b) = a.toNat*b.toNat := by
    rw [WideValue.join,Nat.mul_comm,Nat.add_comm,WideProof.product]
  rw [← eq]
  exact set s fit _ _

theorem copy (s : SvmState) {p : Ptr} (fit : Fits p) (x : Ptr) :
    Writes s (Wide.copy p x) p (value s x) := by
  obtain ⟨u,op,out⟩ := set s fit (s.readU64 x) (s.readU64 (x+8))
  refine ⟨_,?_,out⟩
  simp only [Wide.copy,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero,op]

theorem abs (s : SvmState) {p : Ptr} (fit : Fits p) (x : Ptr) :
    Writes s (Wide.abs p x) p (if 2^127 ≤ value s x then 2^128-value s x else value s x) := by
  simp only [Writes,Wide.abs,Bind.bind,SolanaM.bind,sign,decide_eq_true_eq]
  split
  · have h := negate s fit x
    rw [Nat.mod_eq_of_lt (by omega : 2^128-value s x < 2^128)] at h
    exact h
  · exact copy s fit x

end Program.WideOperation
