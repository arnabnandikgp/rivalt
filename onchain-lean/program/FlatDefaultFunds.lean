import FlatDefaultRead

namespace Program.FlatDefaultFunds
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
open FlatDefaultData (Width)
open FlatDefaultBudget (charges residues)
open LaneEndSigns (wordNat)
variable {a d : Bytes} {i k j m x y : Nat}

open FlatDefaultRead (block Block Journal)
open FlatDefaultAdjust (poolFit settledFit)

theorem bounds (acc : accounting b) :
    funded b - net b < 2^64 ∧ source b - net b < 2^64 ∧ custody b + net b < 2^64 := by
  have low := (residues acc).2.2.2.2
  have high := acc.2.2.2.2.2.2.2
  have left : funded b < 2^64 := OwnerDelegate.readBound b.i.raw.data 76 8
  have right : source b < 2^64 := OwnerDelegate.readBound b.v.raw.data 64 8
  omega

structure Balances (b z : Bundle) : Prop where
  source : FlatDefaultRule.source z = FlatDefaultRule.source b - net b
  vault : custody z = custody b + net b
  fund : funded z = funded b - net b
  ledger : settled z = settled b + net b
  pooled : available z = available b + face b
  allocations : allocated z = allocated b + net b
  account : Wire.read z.r.raw.data 108 8 = Wire.read b.r.raw.data 108 8 + 1
  generation : Wire.read z.ip.raw.data 129 8 = Wire.read b.ip.raw.data 129 8
  quantity : Wire.read z.ip.raw.data 57 8 = Wire.read b.ip.raw.data 57 8
  entries : trading z = 0 ∧ funding z = 0

theorem cleared (xs : Bytes) (w : 157 ≤ xs.length) :
    let z := put xs 97 (encode 32 0)
    RiskWire.signed z 97 16 = 0 ∧ RiskWire.signed z 113 16 = 0 := by
  have eq := (overwrite xs (encode 32 0) 97 (by rw [width];omega)).2.2.1
  rw [width] at eq
  let z := put xs 97 (encode 32 0)
  change (z.drop 97).take 32 = _ at eq
  have lo : Wire.read z 97 16 = 0 := by
    have a := congrArg (List.take 16) eq
    rw [List.take_take,Nat.min_eq_left (by decide : 16 ≤ 32)] at a
    rw [Wire.read,a];rfl
  have hi : Wire.read z 113 16 = 0 := by
    have a := congrArg (List.drop 16) eq
    rw [List.drop_take,List.drop_drop] at a
    change (z.drop 113).take 16 = _ at a
    rw [Wire.read,a];rfl
  change RiskWire.signed z 97 16 = 0 ∧ RiskWire.signed z 113 16 = 0
  simp only [RiskWire.signed,lo,hi]
  decide

theorem balances (w : Width b) (acc : accounting b) (ok : room b) (fit : counters b) :
    Balances b (result b) := by
  obtain ⟨l,v,r⟩ := bounds acc
  have ex := block b.v.raw.data 64 8 _ (by have := w.v;omega) v
  have dst := block b.w.raw.data 64 8 _ (by have := w.w;omega) r
  have src := block b.i.raw.data 76 8 _ (by have := w.i;omega) l
  have ins := src.next 84 8 _ w.i ok.1
  have li := block b.l.raw.data 60 8 _ (by have := w.l;omega)
    (Nat.lt_of_le_of_lt (settledFit fit) (by decide : cap < 2^64))
  have led := li.next 68 8 _ w.l fit.2.2.2.2
  have pool := block b.pool.raw.data 48 16 _ (by have := w.pool;omega) (poolFit acc)
  have seq := pool.next 80 8 _ w.pool fit.2.2.2.1
  have recd := block b.r.raw.data 108 8 _ (by have := w.r;omega) fit.2.1
  have ip := block b.ip.raw.data 97 32 0 (by have := w.ip;omega) (by decide)
  have ledger : settled (result b) = settled b + net b := (led.before 60 8).trans li.here
  refine ⟨ex.here,dst.here,(ins.before 76 8).trans src.here,ledger,(seq.before 48 16).trans pool.here,
    ?_,recd.here,ip.after 129 8,ip.before 57 8,cleared _ w.ip⟩
  have active : SweepFeesRule.active (result b).cash = SweepFeesRule.active b.cash :=
    (led.before 44 8).trans (li.before 44 8)
  have posted : SweepFeesRule.posted (result b).cash = SweepFeesRule.posted b.cash :=
    (led.before 52 8).trans (li.before 52 8)
  change SweepFeesRule.active (result b).cash + SweepFeesRule.posted (result b).cash +
    settled (result b) = SweepFeesRule.active b.cash + SweepFeesRule.posted b.cash + settled b + net b
  simp only [active,posted,ledger,Nat.add_assoc]

end Program.FlatDefaultFunds
