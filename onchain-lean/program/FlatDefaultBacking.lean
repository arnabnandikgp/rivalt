import FlatDefaultBudget

namespace Program.FlatDefaultBacking
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open WideValue (join)
open LaneEndSigns (wordNat)
open FlatDefaultData (Data Width)
open FlatDefaultDebt (low high)
open SweepFeesMath (plus minus)
open SweepFeesEligible (load requireStep totalStep)
variable {amount : Ptr}

open FlatDefaultBudget
variable (im : Data s q msg b) (w : Width b)
include im w

theorem backingChecked {total : Ptr} :
    FlatDefaultPlan.backing (dataPtr q.l) (dataPtr q.pool) (dataPtr q.j) (dataPtr q.w) s =
        .ok total t ↔
      backing b ∧ total.toNat = allocated b ∧ t = s := by
  have a := w.pool
  have j := w.j
  have c := w.w
  have p : s.readU64 (dataPtr q.pool+56) < 0x8000000000000000 ↔ available b < 2^127 := by
    rw [available,←FlatDefaultDebt.wide (a:=b.pool.raw) im.pool.bytes 48 (by omega)]
    have k : s.readU64 (dataPtr q.pool+56) = word b.pool.raw 56 :=
      OwnerRead.wordAt im.pool.bytes 56 (by omega)
    rw [k]
    exact FlatDefaultDebt.beforeSign ..
  have r : s.readU64 (dataPtr q.j+140) < 0x8000000000000000 ↔ prior b < 2^127 := by
    rw [prior,←FlatDefaultDebt.wide (a:=b.j.raw) im.j.bytes 132 (by omega)]
    have k : s.readU64 (dataPtr q.j+140) = word b.j.raw 140 := OwnerRead.wordAt im.j.bytes 140 (by omega)
    rw [k]
    exact FlatDefaultDebt.beforeSign ..
  have k : (s.readU64 (dataPtr q.w+64)).toNat = custody b := read64 im.w.bytes 64 (by omega)
  simp only [FlatDefaultPlan.backing,load,requireStep,Bool.and_eq_true,decide_eq_true_eq,p,r,
    totalStep (b:=b.cash) im.l.bytes w.l,UInt64.le_iff_toNat_le,k,Pure.pure,SolanaM.pure,
    SvmStep.ok.injEq,backing,allocated,cap,SweepFeesRule.cap,and_assoc]
  by_cases fit : SweepFeesRule.allocated b.cash ≤ 10^15
  · rw [SweepFeesMath.pooledNat fit,← UInt64.toNat_inj (a:=SweepFeesMath.pooled b.cash),
      SweepFeesMath.pooledNat fit]
    simp only [eq_comm]
  · simp [fit]

theorem budgetChecked (h : amount.toNat = draw b) {v : Ptr} :
    FlatDefaultPlan.budget (dataPtr q.risk) (dataPtr q.i) (dataPtr q.v) (dataPtr q.j) amount s =
        .ok v t ↔ budget b ∧ v = grossWord b amount ∧ t = s := by
  have a76 : s.readU64 (dataPtr q.i+76) = word b.i.raw 76 :=
    OwnerRead.wordAt im.i.bytes 76 (by have := w.i;omega)
  have a108 : s.readU64 (dataPtr q.j+108) = word b.j.raw 108 :=
    OwnerRead.wordAt im.j.bytes 108 (by have := w.j;omega)
  have a124 : s.readU64 (dataPtr q.j+124) = word b.j.raw 124 :=
    OwnerRead.wordAt im.j.bytes 124 (by have := w.j;omega)
  have a116 : s.readU64 (dataPtr q.j+116) = word b.j.raw 116 :=
    OwnerRead.wordAt im.j.bytes 116 (by have := w.j;omega)
  have a197 : s.readU64 (dataPtr q.risk+197) = word b.risk.raw 197 :=
    OwnerRead.wordAt im.risk.bytes 197 (by have := w.risk;omega)
  have a64 : s.readU64 (dataPtr q.v+64) = word b.v.raw 64 :=
    OwnerRead.wordAt im.v.bytes 64 (by have := w.v;omega)
  simp only [FlatDefaultPlan.budget,load,requireStep,a76,a108,a124,a116,a197,a64,
    FlatDefaultLimits.eligible,h,wordNat,budget,gross,grossWord,funded,source,limit,old,period,
    epoch,Pure.pure,SolanaM.pure,SvmStep.ok.injEq]
  exact and_congr_right fun _ => and_congr eq_comm eq_comm

end Program.FlatDefaultBacking
