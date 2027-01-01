import BackstopExitRule

namespace Program.BackstopExitTime
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open BackstopExitRule
variable {f : Fixed}
variable {c : Raw} {now : Ptr}

def canAsk (now : Ptr) (c : Raw) :=
  word c 110 == 0 && now <= 0x7fffffffffffffff &&
    word c 102 > 0 && word c 102 <= 0x7fffffffffffffff - now

theorem eligible :
    canAsk now c = true ∧ (word c 119 != 0xffffffffffffffff) = true ↔
      allowed now.toBitVec.toInt c := by
  have a := now.toNat_lt
  have b := (word c 102).toNat_lt
  have k := (word c 119).toNat_lt
  have top : (0x7fffffffffffffff : Ptr).toNat = 9223372036854775807 := rfl
  have final : (0xffffffffffffffff : Ptr).toNat = 18446744073709551615 := rfl
  simp only [allowed,deadline,delay,canAsk,Bool.and_eq_true,beq_iff_eq,bne_iff_ne,
    decide_eq_true_eq,BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec,UInt64.le_iff_toNat_le,
    gt_iff_lt,UInt64.lt_iff_toNat_lt,UInt64.toNat_sub,top,ne_eq,← UInt64.toNat_inj,final,
    UInt64.toNat_zero]
  omega

theorem exactWords (ok : allowed now.toBitVec.toInt c) :
    (now+word c 102).toNat = (deadline now.toBitVec.toInt c).toNat ∧
    (word c 119+1).toNat = (word c 119).toNat+1 := by
  have a := now.toNat_lt
  have b := (word c 102).toNat_lt
  simp only [allowed,deadline,delay,BitVec.toInt_eq_toNat_cond,
    UInt64.toNat_toBitVec,UInt64.toNat_add,UInt64.toNat_one] at ok ⊢
  omega

theorem future (ok : allowed rt.now c) : rt.now < deadline rt.now c ∧
    0 < deadline rt.now c ∧ deadline rt.now c < 2^63 := by
  unfold allowed deadline at ok
  unfold deadline
  omega

end Program.BackstopExitTime
