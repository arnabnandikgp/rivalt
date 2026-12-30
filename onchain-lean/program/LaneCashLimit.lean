import LaneCashEligible

namespace Program.LaneCashLimit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideDivide (pack)
open WideMemory (value Fits Apart Stored)
open Portfolio (Row valid settled due)
open CollectContribution (gross price weight products)
open CollectScratch (Area Fields Offsets)
open FundScratch (Tail)
open LaneCashHealth (Policy)
variable {s t u v y z : SvmState} {ctx ip risk size rate q slot r : Ptr}
  {x : Row} {p : Policy} {neg : Bool}
open LaneCashValuation (Layout weighted)
open LaneCashMove (Funds post)
open LaneCashHealth (funded)
open LaneCashDebt (charge used dust)
open LaneEndCredit (unit limit)
variable {m : Funds} {n : Ptr}
open LaneCashSettlement (Source)
open LaneCashCollected (Position)

open LaneCashEligible (calculate)

def permits (x : Row) (p : Policy) (n : Ptr) :=
  0 < n.toNat ∧ x.leg.q.natAbs + p.reservedBase ≤ p.baseLimit ∧ p.stressBps ≤ 10000

def check (n lots reserved size rate : Ptr) :=
  n > 0 && reserved <= lots && size <= lots-reserved && rate <= 10000

theorem test (n lots reserved size rate : Ptr) (read : lots.toNat = p.baseLimit)
    (locked : reserved.toNat = p.reservedBase) (amount : size.toNat = x.leg.q.natAbs)
    (stress : rate.toNat = p.stressBps) :
    check n lots reserved size rate ↔ permits x p n := by
  have sum := LaneCashCapacity.two lots reserved size
  simp only [check,Bool.and_eq_true,decide_eq_true_eq,permits,← amount,← stress,← read,← locked,
    gt_iff_lt,UInt64.lt_iff_toNat_lt,UInt64.toNat_zero]
  have lim : rate ≤ 10000 ↔ rate.toNat ≤ 10000 := UInt64.le_iff_toNat_le
  rw [lim,Nat.add_comm size.toNat,← sum]
  simp only [and_assoc]

def stage (ctx ip l b risk n : Ptr) : SolanaM Ptr := do
  let q ← loadU64 ip 57
  let lots ← loadU64 l 142
  let reserved ← loadU64 l 150
  let rate := (← loadU16 b 50).toUInt64
  SolanaM.require (check n lots reserved (CollectLeg.size q) rate) 6012
  calculate ctx ip risk (CollectLeg.size q) rate n (CollectLeg.short q)

theorem split (ctx ip l b n : Ptr) :
    LaneCashRisk.prepare ctx ip l b n =
    (do let risk ← Collect.snapshot ctx (ip+53);stage ctx ip l b risk n : SolanaM Ptr) := by
  simp only [LaneCashRisk.prepare,stage,check,calculate,CollectLeg.size,CollectLeg.short,decide_eq_true_eq]

theorem step (s : SvmState) (ctx ip l b risk n : Ptr) :
    stage ctx ip l b risk n s =
    let q := s.readU64 (ip+57)
    let rate := (s.readU16 (b+50)).toUInt64
    if check n (s.readU64 (l+142)) (s.readU64 (l+150)) (CollectLeg.size q) rate then
      calculate ctx ip risk (CollectLeg.size q) rate n (CollectLeg.short q) s
    else .err 6012 s := by
  have word (p k : Ptr) : loadU64 p k s = .ok (s.readU64 (p+k)) s := rfl
  have half : loadU16 b 50 s = .ok (s.readU16 (b+50)) s := rfl
  rw [stage,CollectSequence.bind (word ip 57),CollectSequence.bind (word l 142),
    CollectSequence.bind (word l 150),CollectSequence.bind half,SolanaM.require]
  dsimp only
  split <;> rfl

theorem quantity (h : CollectLeg.leg s (ip+53) = x.leg) :
    (CollectLeg.size (s.readU64 (ip+57))).toNat = x.leg.q.natAbs ∧
    (CollectLeg.short (s.readU64 (ip+57)) = true ↔ x.leg.q < 0) := by
  rw [← h]
  have eq : ip+53+4 = ip+57 := by rw [UInt64.add_assoc];rfl
  simp only [CollectLeg.leg,eq]
  exact CollectLeg.quantity _

end Program.LaneCashLimit
