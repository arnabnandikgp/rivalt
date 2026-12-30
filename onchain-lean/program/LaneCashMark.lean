import LaneCashNet

namespace Program.LaneCashMark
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

theorem chain (a b c d e k : SolanaM Unit) (neg : Bool) :
    (do
        a
        if neg then b
        c
        d
        e
        k : SolanaM Unit) =
    (do
      (do a; if neg then b : SolanaM Unit)
      (do c; d; e : SolanaM Unit)
      k : SolanaM Unit) := by
  cases neg <;> simp only [Bool.false_eq_true,ite_false,ite_true,GovernRole.assoc,CreateInvoke.pureBind]

theorem last (ctx ip q : Ptr) (neg : Bool) :
    (do
      Wide.times q q 1000000
      if neg then Wide.negate q q
      Wide.sub q q (ip+65)
      Wide.add q q (ctx+176)
      Wide.add q q (ctx+192)
      if ← Wide.sign q then Wide.negate (ctx+112) q : SolanaM Unit) =
    (do
      CollectMark.mark q (ip+53) (ctx+160) (neg = true)
      LaneCashValuation.loss (ctx+112) q : SolanaM Unit) := by
  rw [show ip+65 = ip+53+12 by rw [UInt64.add_assoc];rfl,
    show ctx+176 = ctx+160+16 by rw [UInt64.add_assoc];rfl,
    show ctx+192 = ctx+160+32 by rw [UInt64.add_assoc];rfl]
  rw [CollectMark.mark,GovernRole.assoc]
  exact chain _ _ _ _ _ _ neg

theorem middle (ctx ip risk q size raw rate : Ptr) (neg : Bool) :
    (do
      Wide.product q size raw
      Wide.times (ctx+96) q (← loadU16 risk 177).toUInt64
      Wide.times (ctx+80) q rate
      Wide.times q q 1000000
      if neg then Wide.negate q q
      Wide.sub q q (ip+65)
      Wide.add q q (ctx+176)
      Wide.add q q (ctx+192)
      if ← Wide.sign q then Wide.negate (ctx+112) q : SolanaM Unit) =
    LaneCashNet.calculate ctx risk q size raw rate (ip+53) (ctx+160) neg := by
  simp only [LaneCashNet.calculate,LaneCashMargins.write,GovernRole.assoc,last]

theorem split (ctx ip risk size rate : Ptr) (neg : Bool) :
    LaneCashRisk.mark ctx ip risk size rate neg = (do
      let raw ← loadU64 risk 135
      let q ← stackAlloc 48
      LaneCashMirror.save ctx risk raw
      LaneCashNet.calculate ctx risk q size raw rate (ip+53) (ctx+160) neg : SolanaM Unit) := by
  simp only [LaneCashRisk.mark,LaneCashMirror.save,GovernRole.assoc,middle]

structure Inputs (s : SvmState) (ctx ip risk size rate : Ptr) (neg : Bool)
    (x : Row) (p : Policy) : Prop where
  layout : Layout ctx ip risk
  space : 48 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ ctx.toNat
  admitted : valid x
  fields : Fields s (ip+53) (ctx+160) risk x
  index : value s (risk+181) = pack x.index
  old : value s (ctx+112) = 0
  count : size.toNat = x.leg.q.natAbs
  sign : neg = true ↔ x.leg.q < 0
  read : rate.toNat = p.stressBps
  bound : p.stressBps ≤ 10000

structure Output (s t : SvmState) (ctx : Ptr) (x : Row) (p : Policy) : Prop where
  px : value t (ctx+432) = x.price.toNat
  idx : value t (ctx+448) = pack x.index
  initial : value t (ctx+96) * 1000000 = LaneCashHealth.gross x * x.initial.toNat
  stress : value t (ctx+80) * 1000000 = LaneCashHealth.gross x * p.stressBps
  loss : value t (ctx+112) = LaneCashHealth.unpaid x
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    (j.toNat < ctx.toNat+80 ∨ ctx.toNat+128 ≤ j.toNat) →
    (j.toNat < ctx.toNat+432 ∨ ctx.toNat+464 ≤ j.toNat) → t.mem j = s.mem j
  level : t.stackSp.toNat+48 = s.stackSp.toNat
  quiet : traceOf t = traceOf s

theorem combine (h : Inputs s ctx ip risk size rate neg x p) (depth : q.toNat+48 = s.stackSp.toNat)
    (mirror : LaneCashMirror.Result {s with stackSp := q} u ctx x)
    (net : LaneCashNet.Result u t ctx q x p) : Output s t ctx x p := by
  have scale := (LaneCashValuation.scale h.admitted).2
  have lo := h.below
  have room : ctx.toNat+472 ≤ 2^64 := Nat.le_trans h.layout.lower
    (Nat.le_trans (Nat.le_add_right _ _) h.layout.pos)
  have a : (ctx+432).toNat = ctx.toNat+432 := u64_add_ofNat_toNat_noWrap (k:=432) (by omega)
  have b : (ctx+448).toNat = ctx.toNat+448 := u64_add_ofNat_toNat_noWrap (k:=448) (by omega)
  have eq (p : Ptr) (fit : Fits p) (high : ctx.toNat+128 ≤ p.toNat) :
      value t p = value u p := WideMemory.unchanged fit (fun j _ _ => net.keep j (by omega) (.inr (by omega)))
  refine ⟨?_,?_,?_,?_,net.loss,?_,?_,net.quiet.trans mirror.quiet⟩
  · exact (eq _ (by unfold Fits;omega) (by omega)).trans mirror.px
  · exact (eq _ (by unfold Fits;omega) (by omega)).trans mirror.idx
  · rw [net.initial,weight,scale]
  · rw [net.stress,weighted,scale]
  · intro j hi out apart
    exact (net.keep j (by omega) out).trans (mirror.keep j apart)
  · rw [net.level,mirror.level]
    exact depth

end Program.LaneCashMark
