import LaneCashCharged

namespace Program.LaneCashReleased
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

structure Output (s t : SvmState) (ctx : Ptr) (x : Row) (m : Funds) : Prop where
  position : Position t ctx x
  cost : (t.readU64 (ctx+144)).toNat = charge (due x).toNat m.fraction
  left : (t.readU64 (ctx+464)).toNat = m.fraction - used (due x).toNat m.fraction
  surplus : value t (ctx+224) = dust (due x).toNat m.fraction
  px : value t (ctx+432) = x.price.toNat
  idx : value t (ctx+448) = pack x.index
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    (j.toNat < ctx.toNat+80 ∨ ctx.toNat+128 ≤ j.toNat) →
    (j.toNat < ctx.toNat+144 ∨ ctx.toNat+152 ≤ j.toNat) →
    (j.toNat < ctx.toNat+160 ∨ ctx.toNat+240 ≤ j.toNat) →
    (j.toNat < ctx.toNat+432 ∨ ctx.toNat+472 ≤ j.toNat) → t.mem j = s.mem j
  level : t.stackSp.toNat+112 = s.stackSp.toNat
  quiet : traceOf t = traceOf s

theorem make (h : Source s ctx ip risk size rate neg x p m)
    (paid : LaneCashCharged.Result s u ctx x m) (mark : LaneCashMark.Output u v ctx x p)
    (res : LaneCashSpare.Frame v t) : Output s t ctx x m := by
  have lo := h.below
  have high := h.layout.lower
  have cap := h.layout.pos
  have room : ctx.toNat+472 ≤ 2^64 := by omega
  have a : (ctx+144).toNat = ctx.toNat+144 := u64_add_ofNat_toNat_noWrap (k:=144) (by omega)
  have b : (ctx+464).toNat = ctx.toNat+464 := u64_add_ofNat_toNat_noWrap (k:=464) (by omega)
  have c : (ctx+224).toNat = ctx.toNat+224 := u64_add_ofNat_toNat_noWrap (k:=224) (by omega)
  have d : (ctx+432).toNat = ctx.toNat+432 := u64_add_ofNat_toNat_noWrap (k:=432) (by omega)
  have e : (ctx+448).toNat = ctx.toNat+448 := u64_add_ofNat_toNat_noWrap (k:=448) (by omega)
  have one := paid.level
  have two := mark.level
  have three := res.level
  have keep (j : Ptr) (above : ctx.toNat+128 ≤ j.toNat)
      (away : j.toNat < ctx.toNat+432 ∨ ctx.toNat+464 ≤ j.toNat) :
      t.mem j = u.mem j :=
    (res.keep j (.inr (by omega))).trans (mark.keep j (by omega) (.inr above) away)
  have word (q : Ptr) (fit : q.toNat+8 ≤ 2^64) (above : ctx.toNat+128 ≤ q.toNat)
      (away : q.toNat+8 ≤ ctx.toNat+432 ∨ ctx.toNat+464 ≤ q.toNat) :
      t.readU64 q = u.readU64 q :=
    MemBytes.readU64_of_mem_eq fit (fun j _ _ => keep j (by omega) (by omega))
  have wide (q : Ptr) (fit : Fits q) (hi : ctx.toNat ≤ q.toNat) : value t q = value v q :=
    WideMemory.unchanged fit (fun j _ _ => res.keep j (.inr (by omega)))
  refine ⟨LaneCashCollected.copy paid.position room (fun j _ _ => keep j (by omega) (by omega)),
    ?_,?_,?_,?_,?_,?_,by omega,res.quiet.trans (mark.quiet.trans paid.quiet)⟩
  · rw [word _ (by omega) (by omega) (by omega),paid.cost]
  · rw [word _ (by omega) (by omega) (by omega)]
    exact Nat.eq_sub_of_add_eq paid.left
  · exact (WideMemory.unchanged (by unfold Fits;omega)
      (fun j _ _ => keep j (by omega) (by omega))).trans paid.surplus
  · exact (wide _ (by unfold Fits;omega) (by omega)).trans mark.px
  · exact (wide _ (by unfold Fits;omega) (by omega)).trans mark.idx
  · intro j above l x y z
    exact (res.keep j (.inr (by omega))).trans ((mark.keep j (by omega) l (by omega)).trans
      (paid.keep j above x y (by omega)))

end Program.LaneCashReleased
