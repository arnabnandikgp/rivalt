import CollectMagnitudes

namespace Program.CollectBounds
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory OwnerImage GovernInput CollectLeg CollectMagnitudes

def check (b slot n : Ptr) (neg : Bool) : SolanaM Unit := do
  SolanaM.require ((← Wide.sign (slot+12)) == neg &&
    ((← loadU64 b 24) > 0 || (← loadU64 b 16) >= n * 1000000) &&
    !(← Wide.less b (b+16)) && !(← Wide.less b (b+32)) &&
    (← Collect.multiple (b+16) 1000000) && (← Collect.multiple (b+32) n)) 6012

theorem minimum (s : SvmState) (b n : Ptr) (lim : n.toNat ≤ 100000000) :
    (s.readU64 (b+24) > 0 ∨ s.readU64 (b+16) ≥ n * 1000000) ↔
      n.toNat * 1000000 ≤ value s (b+16) := by
  have fit : (n*1000000).toNat = n.toNat*1000000 := by
    rw [UInt64.toNat_mul,show (1000000:Ptr).toNat = 1000000 by rfl,Nat.mod_eq_of_lt (by omega)]
  simp only [gt_iff_lt,ge_iff_le,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,
    fit,UInt64.toNat_zero,value,WideValue.join,UInt64.add_assoc,UInt64.reduceAdd]
  have := (s.readU64 (b+24)).toNat_lt
  omega

theorem negative (s : SvmState) (p : Ptr) :
    2^127 ≤ value s p ↔ FundSigned.signed (value s p) < 0 := by
  have := WideMemory.size s p
  unfold FundSigned.signed
  split <;> omega

variable {s : SvmState} {n b slot : Ptr} {l : Risk.Leg} {neg : Bool}

def allowed (s : SvmState) (b slot n : Ptr) (neg : Bool) : Bool :=
  (decide (2^127 ≤ value s (slot+12)) == neg) &&
    (s.readU64 (b+24) > 0 || s.readU64 (b+16) >= n * 1000000) &&
    !(decide (value s b < value s (b+16))) && !(decide (value s b < value s (b+32))) &&
    decide (value s (b+16) % 1000000 = 0) && decide (value s (b+32) % n.toNat = 0)

theorem step {α : Type} {s : SvmState} {op : SolanaM α} {v : α}
    (h : op s = .ok v s) (k : α → SolanaM Unit) : (op >>= k) s = k v s := by
  simp only [Bind.bind,SolanaM.bind,h]

theorem reads (s : SvmState) (b slot n : Ptr) (neg : Bool)
    (pos : 0 < n.toNat) (lim : n.toNat ≤ 100000000) :
    check b slot n neg s = SolanaM.require (allowed s b slot n neg) 6012 s := by
  have basis := CollectMultiple.read s (b+16) 1000000 (by decide) (by decide)
  have cp := CollectMultiple.read s (b+32) n pos lim
  have hi : loadU64 b 24 s = .ok (s.readU64 (b+24)) s := rfl
  have lo : loadU64 b 16 s = .ok (s.readU64 (b+16)) s := rfl
  rw [check,step (WideOperation.sign s (slot+12)),step hi,step lo,
    step (WideOperation.less s b (b+16)),step (WideOperation.less s b (b+32)),step basis,step cp]
  rfl

theorem accepted (c : Cells s b slot l) (q : n.toNat = l.q.natAbs)
    (sign : neg = true ↔ l.q < 0) (pos : 0 < n.toNat) (lim : n.toNat ≤ 100000000) (t : SvmState) :
    check b slot n neg s = .ok () t ↔ Aligned l ∧ t = s := by
  rw [reads s b slot n neg pos lim,require_ok_iff]
  simp only [allowed,Bool.and_eq_true,Bool.or_eq_true,Bool.not_eq_true',
    decide_eq_false_iff_not,beq_iff_eq,decide_eq_true_eq]
  rw [minimum s b n lim,Bool.eq_iff_iff,decide_eq_true_eq,negative,c.sign,sign]
  simp only [c.limit,c.basis,c.checkpoint,q,Aligned,Nat.not_lt,and_assoc]

end Program.CollectBounds
