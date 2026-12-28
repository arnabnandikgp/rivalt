import FundFresh

namespace Program.FundContext
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundSpec FundingWire

def period (f : Raw) : UInt64 := if byte f 42 == 1 then 60 else 3600
def stop (s : SvmState) (ap : Ptr) := s.readU64 (ap+205)
def start (a f : Raw) := int a 205 8 - (config f).seconds

structure Images (s : SvmState) (ap fp xp : Ptr) (a f x : Raw) : Prop where
  risk : BytesAt s ap a.data
  fund : BytesAt s fp f.data
  acc : BytesAt s xp x.data
  riskSize : a.data.length = 243
  fundSize : f.data.length = 283
  accSize : x.data.length = 150

def Ready (a f x : Raw) :=
  word x 42 = word a 197 ∧ (config f).seconds ≤ int a 205 8 ∧
  Portfolio.within (int a 181 16) scale = true

variable {s : SvmState} {ap fp xp : Ptr} {a f x : Raw}

theorem profile (f : Raw) :
    (period f).toNat = (config f).seconds ∧
    (((config f).seconds = 60 ∧ (config f).hold = 10) ∨
      ((config f).seconds = 3600 ∧ (config f).hold = 60)) := by
  unfold config period schedule
  split <;> simp

theorem seconds (im : BytesAt s fp f.data) (size : f.data.length = 283) :
    Fund.seconds fp s = .ok (period f) s := by
  have e : s.readU8 (fp+42) = byte f 42 := AccountImage.asByte im 42 (by omega)
  simp only [Fund.seconds,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,e];rfl

theorem mark (im : BytesAt s fp f.data) (size : f.data.length = 283)
    (count : Wire.read f.data 63 4 ≤ 32) :
    Fund.mark fp s = .ok (fp+UInt64.ofNat (offset f)) s := by
  have n : (s.readU32 (fp+63)).toUInt64.toNat = Wire.read f.data 63 4 := by
    rw [UInt32.toNat_toUInt64]
    exact read32 im 63 (by omega)
  have cap : (s.readU32 (fp+63)).toUInt64 ≤ 32 := UInt64.le_iff_toNat_le.mpr
    (by rw [n];exact count)
  have addr : fp+67+4*(s.readU32 (fp+63)).toUInt64 = fp+UInt64.ofNat (offset f) := by
    rw [offset,← n,UInt64.ofNat_add,UInt64.ofNat_mul,UInt64.ofNat_toNat,UInt64.add_assoc];rfl
  simp only [Fund.mark,Bind.bind,SolanaM.bind,loadU32,rawLoadU32,
    Owner.check,SolanaM.require,cap,decide_true,ite_true,SolanaM.pure,addr];rfl

theorem deadline (time p : Ptr) :
    (p ≤ time ∧ time < 0x8000000000000000) ↔ (p.toNat : Int) ≤ time.toBitVec.toInt := by
  have := time.toNat_lt
  simp only [UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,BitVec.toInt_eq_toNat_cond,
    UInt64.toNat_toBitVec,show (0x8000000000000000:UInt64).toNat = 2^63 by rfl]
  omega

theorem Images.stopTime (im : Images s ap fp xp a f x) :
    (stop s ap).toBitVec.toInt = int a 205 8 :=
  OwnerDelegate.signedRead (read64 im.risk 205 (by rw [im.riskSize];decide))

theorem Images.window (im : Images s ap fp xp a f x) (h : Ready a f x) :
    ((stop s ap - period f).toNat : Int) = start a f ∧
    ((stop s ap).toNat : Int) = int a 205 8 ∧ (stop s ap).toNat < 2^63 := by
  have d := (deadline (stop s ap) (period f)).mpr
    (by rw [(profile f).1,im.stopTime];exact h.2.1)
  have e : (stop s ap).toNat < 2^63 := UInt64.lt_iff_toNat_lt.mp d.2
  have time := im.stopTime
  simp only [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec] at time
  have lo := UInt64.le_iff_toNat_le.mp d.1
  rw [start,UInt64.toNat_sub_of_le _ _ d.1,← (profile f).1]
  omega

theorem checked (im : Images s ap fp xp a f x) (t : SvmState) :
    Fund.context ap fp xp s = .ok () t ↔ Ready a f x ∧ t = s := by
  have left : s.readU64 (xp+42) = word x 42 :=
    OwnerRead.wordAt im.acc 42 (by rw [im.accSize];decide)
  have right : s.readU64 (ap+197) = word a 197 :=
    OwnerRead.wordAt im.risk 197 (by rw [im.riskSize];decide)
  have price : FundSigned.signed (value s (ap+181)) = int a 181 16 :=
    FundSigned.decode im.risk 181 (by rw [im.riskSize];decide)
  have limit : (int a 181 16).natAbs ≤ 10^21 ↔ Portfolio.within (int a 181 16) scale = true := by
    simp only [Portfolio.within,scale,Bool.and_eq_true,decide_eq_true_eq];omega
  have endTime := deadline (stop s ap) (period f)
  rw [(profile f).1,im.stopTime] at endTime
  unfold stop at endTime
  simp only [Fund.context,bind_ok_iff,OwnerContext.one,loadU64,rawLoadU64,
    SvmStep.ok.injEq,require_ok_iff,left,Bool.and_eq_true,decide_eq_true_eq,
    beq_iff_eq,ge_iff_le,Ready,← limit,← endTime]
  have sec := seconds im.fund im.fundSize
  have lim := FundSigned.bounded s (ap+181)
  rw [price] at lim
  grind

end Program.FundContext
