import FundIncrementCore

namespace Program.FundIncrement
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundClip FundSpec

def scratch (s : SvmState) := s.stackSp-80
def alloc (s : SvmState) := {s with stackSp := scratch s}

def staged (k e period cap : Ptr) : SolanaM Unit := do
  let p ← stackAlloc 80
  let covered := (← loadU32 e 124).toUInt64
  let price ← loadU64 k 0
  SolanaM.require (cap <= 10000 && (← loadU64 k 8) == 0 &&
    0 < price && price <= 1000000000000000) 6032
  FundIncrementCore.compute p (e+160) (e+128) covered cap period price

def direct (num q r d src coverage cap period value : Ptr) : SolanaM Unit := do
  Wide.abs num src
  Wide.scale (num+16)
  Wide.times (num+16) (num+16) (8*coverage)
  Wide.times (num+32) (num+16) cap
  Wide.times (num+48) num 10000
  if ← Wide.less (num+32) (num+48) then
    Wide.set num cap 0
    Wide.set (num+16) 10000 0
  Wide.times num num period
  Wide.times d (num+16) 3600
  Wide.product (num+64) value 1000000
  Wide.divide q r num (num+64) d (← Wide.sign src)

theorem regroup (a b c d e f g x y z last : SolanaM Unit) (clip : SolanaM Bool) :
    (do
      (do a; b; c; d; e : SolanaM Unit)
      (do if ← clip then f; g : SolanaM Unit)
      (do x; y; z : SolanaM Unit)
      last : SolanaM Unit) =
    (do
      a
      b
      c
      d
      e
      if ← clip then
        f
        g
      x
      y
      z
      last : SolanaM Unit) := by
  simp only [GovernRole.assoc,WideStep.branch,OwnerScan.pureBind]

theorem directEq (p q src covered cap period price : Ptr) :
    FundIncrementCore.compute p q src covered cap period price =
      direct p q (q+16) (q+32) src covered cap period price := by
  exact regroup (Wide.abs p src) (Wide.scale (p+16)) (Wide.times (p+16) (p+16) (8*covered))
    (Wide.times (p+32) (p+16) cap) (Wide.times (p+48) p 10000)
    (Wide.set p cap 0) (Wide.set (p+16) 10000 0)
    (Wide.times p p period) (Wide.times (q+32) (p+16) 3600) (Wide.product (p+64) price 1000000)
    (do Wide.divide q (q+16) p (p+64) (q+32) (← Wide.sign src))
    (Wide.less (p+32) (p+48))

theorem parts (k e period cap : Ptr) :
    Fund.increment k e period cap = staged k e period cap := by
  have last (e : Ptr) : e+160+16 = e+176 := by rw [UInt64.add_assoc];rfl
  have den (e : Ptr) : e+160+32 = e+192 := by rw [UInt64.add_assoc];rfl
  simp only [staged,directEq,last,den]
  rfl

structure Input (s : SvmState) (k e period cap : Ptr) (z : Terms) : Prop where
  room : 80 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ e.toNat
  size : e.toNat+208 ≤ 2^64
  time : period.toNat = z.cfg.seconds
  capWord : cap.toNat = z.cfg.cap
  coverage : (s.readU32 (e+124)).toNat = z.covered
  price : (FundSigned.signed (value s k)).toNat = z.price
  mag : FundSigned.signed (value s (e+128)) = z.integral
  seconds : z.cfg.seconds ≤ 3600
  positive : 0 < z.covered
  span : z.covered ≤ z.cfg.seconds
  integral : z.integral.natAbs ≤ 10^21*z.covered

def Allowed (z : Terms) := 0 < z.price ∧ z.price ≤ 10^15 ∧ z.cfg.cap ≤ 10000

variable {s : SvmState} {k e period cap : Ptr} {z : Terms} (h : Input s k e period cap z)

include h in
theorem guard :
    (cap <= 10000 && s.readU64 (k+8) == 0 && 0 < s.readU64 (k+0) &&
      s.readU64 (k+0) <= 1000000000000000) = true ↔ Allowed z := by
  have lo := (s.readU64 k).toNat_lt
  have hi := (s.readU64 (k+8)).toNat_lt
  have price := h.price
  unfold FundSigned.signed value WideValue.join at price
  simp only [Allowed,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,UInt64.add_zero,
    UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,← UInt64.toNat_inj,UInt64.toNat_zero,
    show (10000:Ptr).toNat = 10000 by rfl,show (1000000000000000:Ptr).toNat = 10^15 by rfl,h.capWord]
  omega

include h in
theorem low (ok : Allowed z) : (s.readU64 (k+0)).toNat = z.price := by
  have cond := (guard h).mpr ok
  simp only [Bool.and_eq_true,beq_iff_eq] at cond
  have price := h.price
  have lo := (s.readU64 k).toNat_lt
  simp only [FundSigned.signed,value,WideValue.join,cond.1.1.2,UInt64.toNat_zero] at price
  rw [UInt64.add_zero]
  omega

include h in
theorem run :
    Spec s (Fund.increment k e period cap) (Allowed z)
      (fun t => FundIncrementCore.Output (alloc s) t (scratch s) (e+160)
        (increment z.cfg z.price z.integral z.covered)) := by
  have room := h.room
  have sp := h.below
  have size := h.size
  have pos : (scratch s).toNat+80 = s.stackSp.toNat := by
    rw [scratch,u64_sub_toNat_noWrap (by change 80 ≤ _;omega),show (80:Ptr).toNat = 80 by rfl];omega
  have dst : (e+160).toNat = e.toNat+160 := u64_add_ofNat_toNat_noWrap (k := 160) (by omega)
  have src : (e+128).toNat = e.toNat+128 := u64_add_ofNat_toNat_noWrap (k := 128) (by omega)
  have layout : FundScratch.Layout (scratch s) (e+160) := ⟨by omega,by omega⟩
  rw [parts,staged]
  apply loadThen (show stackAlloc 80 s = .ok (scratch s) (alloc s) by rfl)
  apply loadThen (show loadU32 e 124 (alloc s) = .ok (s.readU32 (e+124)) (alloc s) by rfl)
  apply wordThen
  apply wordThen
  rw [← and_true (Allowed z)]
  apply requireThen (guard h)
  intro ok
  obtain ⟨t,op,out⟩ := FundIncrementCore.run (s := alloc s) (src := e+128) layout
    (show Valid z from ⟨h.seconds,h.positive,h.span,ok.2.2,ok.1,ok.2.1,h.integral⟩)
    h.mag (by omega) (by omega)
    (show (s.readU32 (e+124)).toUInt64.toNat = z.covered by rw [UInt32.toNat_toUInt64,h.coverage])
    h.capWord h.time (low h ok)
  exact build op out

end Program.FundIncrement
