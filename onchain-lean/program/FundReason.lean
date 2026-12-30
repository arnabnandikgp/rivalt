import FundSampleEntry

namespace Program.FundReason
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire

/-! Insufficient coverage wins over a missing or stale closing mark.
The unsigned timestamp comparisons only agree with signed time when
the epoch closes within the nonnegative signed range. -/
def reason (period covered : Nat) (fresh : Bool) : UInt64 :=
  if 5*covered < 4*period then 1 else if fresh then 0 else 2

def bad (v : Nat) (pub taken stop : Ptr) : Bool :=
  decide (v = 0) || decide (2^127 ≤ v) || pub > taken || taken > stop || stop-pub > 600

theorem timely (v : Nat) (size : v < 2^128) (pub taken stop : Ptr)
    (bound : stop.toNat < 2^63) :
    bad v pub taken stop = false ↔
      0 < FundSigned.signed v ∧ 0 ≤ pub.toBitVec.toInt ∧ pub.toBitVec.toInt ≤ taken.toBitVec.toInt ∧
      taken.toBitVec.toInt ≤ (stop.toNat : Int) ∧ (stop.toNat : Int)-pub.toBitVec.toInt ≤ 600 := by
  have p := pub.toNat_lt
  have a := taken.toNat_lt
  simp only [bad,Bool.or_eq_false_iff,decide_eq_false_iff_not,gt_iff_lt,UInt64.lt_iff_toNat_lt,
    UInt64.toNat_sub,show (600:UInt64).toNat = 600 by rfl,FundSigned.signed,
    BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec]
  omega

theorem short (period covered : UInt64) (p : period.toNat ≤ 3600) (c : covered.toNat ≤ 3600) :
    5*covered < 4*period ↔ 5*covered.toNat < 4*period.toNat := by
  rw [UInt64.lt_iff_toNat_lt,UInt64.toNat_mul,UInt64.toNat_mul,
    show (5:UInt64).toNat = 5 by rfl,show (4:UInt64).toNat = 4 by rfl]
  rw [Nat.mod_eq_of_lt (by omega),Nat.mod_eq_of_lt (by omega)]

theorem source (s : SvmState) (k stop period covered : Ptr) :
    Fund.reason k stop period covered s =
      .ok (if 5*covered < 4*period then 1 else
        if bad (value s k) (s.readU64 (k+16)) (s.readU64 (k+24)) stop then 2 else 0) s := by
  by_cases h : 5*covered < 4*period
  · simp only [Fund.reason,h,ite_true];rfl
  · simp only [Fund.reason,h,ite_false,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,
      WideOperation.zero,WideOperation.sign]
    have branch (b : Bool) :
        (if b then pure 2 else pure 0 : SolanaM UInt64) s =
          .ok (if b then 2 else 0) s := by cases b <;> rfl
    exact branch (bad (value s k) (s.readU64 (k+16)) (s.readU64 (k+24)) stop)

theorem checked {s : SvmState} {fp : Ptr} {f : Raw} (im : BytesAt s fp f.data)
    (len : f.data.length = 283) (count : Wire.read f.data 63 4 ≤ 32)
    (stop period covered : Ptr) (bound : stop.toNat < 2^63)
    (p : period.toNat ≤ 3600) (c : covered.toNat ≤ 3600) :
    Fund.reason (fp+UInt64.ofNat (offset f)) stop period covered s =
      .ok (reason period.toNat covered.toNat (validMark f stop.toNat)) s := by
  have size : offset f ≤ 195 := by unfold offset;omega
  have price : FundSigned.signed (value s (fp+UInt64.ofNat (offset f))) = int f (offset f) 16 :=
    FundSigned.decode im _ (by omega)
  have pub : (s.readU64 (fp+UInt64.ofNat (offset f+16))).toBitVec.toInt = int f (offset f+16) 8 :=
    OwnerDelegate.signedRead (read64 im _ (by omega))
  have taken : (s.readU64 (fp+UInt64.ofNat (offset f+24))).toBitVec.toInt = int f (offset f+24) 8 :=
    OwnerDelegate.signedRead (read64 im _ (by omega))
  rw [UInt64.ofNat_add,← UInt64.add_assoc] at pub taken
  rw [show UInt64.ofNat 16 = 16 by rfl] at pub
  rw [show UInt64.ofNat 24 = 24 by rfl] at taken
  let k := fp+UInt64.ofNat (offset f)
  have fresh : bad (value s k) (s.readU64 (k+16)) (s.readU64 (k+24)) stop = false ↔
      validMark f stop.toNat = true := by
    rw [timely _ (WideMemory.size ..) _ _ _ bound]
    unfold k
    rw [price,pub,taken]
    simp only [validMark,Bool.and_eq_true,decide_eq_true_eq,and_assoc]
  simp only [source,reason,short _ _ p c]
  split
  · rfl
  · unfold k at fresh
    split <;> split <;> first | rfl | grind

end Program.FundReason
