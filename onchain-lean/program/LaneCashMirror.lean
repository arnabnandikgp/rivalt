import LaneCashValuation

namespace Program.LaneCashMirror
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

def save (ctx risk raw : Ptr) : SolanaM Unit := do
  Wide.product (ctx+432) raw 1000000
  Wide.copy (ctx+448) (risk+181)

structure Result (s t : SvmState) (ctx : Ptr) (x : Row) : Prop where
  px : value t (ctx+432) = x.price.toNat
  idx : value t (ctx+448) = pack x.index
  keep : ∀ j : Ptr, j.toNat < ctx.toNat+432 ∨ ctx.toNat+464 ≤ j.toNat → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

theorem run (h : Layout ctx ip risk) (ok : valid x)
    (raw : Ptr) (read : raw.toNat = price x)
    (idx : value s (risk+181) = pack x.index) :
    ∃ t, save ctx risk raw s = .ok () t ∧ Result s t ctx x := by
  obtain ⟨_,_,_,_⟩ := h
  have a : (ctx+432).toNat = ctx.toNat+432 := u64_add_ofNat_toNat_noWrap (k:=432) (by omega)
  have b : (ctx+448).toNat = ctx.toNat+448 := u64_add_ofNat_toNat_noWrap (k:=448) (by omega)
  have c : (risk+181).toNat = risk.toNat+181 := u64_add_ofNat_toNat_noWrap (k:=181) (by omega)
  have fa : Fits (ctx+432) := by unfold Fits;omega
  have fb : Fits (ctx+448) := by unfold Fits;omega
  have fc : Fits (risk+181) := by unfold Fits;omega
  obtain ⟨u,mul,priceAt⟩ := WideOperation.product s fa raw 1000000
  obtain ⟨t,copy,indexAt⟩ := WideOperation.copy u fb (risk+181)
  rw [read,show (1000000:Ptr).toNat = 1000000 by rfl,(LaneCashValuation.scale ok).1] at priceAt
  rw [priceAt.other fc (.inl (by omega)),idx] at indexAt
  refine ⟨t,(bind_ok_iff ..).mpr ⟨(),_,mul,copy⟩,?_,indexAt.eq,?_,indexAt.level.trans priceAt.level,
    indexAt.quiet.trans priceAt.quiet⟩
  · exact (indexAt.other fa (.inr (by omega))).trans priceAt.eq
  · intro j out
    exact (indexAt.keep j (by unfold WideMemory.Outside inSpanNat;omega)).trans
      (priceAt.keep j (by unfold WideMemory.Outside inSpanNat;omega))

theorem inputs (h : Layout ctx ip risk) (out : Result s t ctx x)
    (f : Fields s (ip+53) (ctx+160) risk x) (old : value s (ctx+112) = 0) :
    Fields t (ip+53) (ctx+160) risk x ∧ value t (ctx+112) = 0 := by
  have area := LaneCashValuation.area h
  have off := CollectScratch.offsets area
  obtain ⟨_,_,_,_⟩ := h
  have a : (ip+53).toNat = ip.toNat+53 := u64_add_ofNat_toNat_noWrap (k:=53) (by omega)
  have b : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k:=160) (by omega)
  have c : (ip+53+12).toNat = (ip+53).toNat+12 := u64_add_ofNat_toNat_noWrap (k:=12) (by omega)
  have d : (ctx+160+16).toNat = (ctx+160).toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have e : (ctx+160+32).toNat = (ctx+160).toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  have g : (ctx+160+48).toNat = (ctx+160).toNat+48 := u64_add_ofNat_toNat_noWrap (k:=48) (by omega)
  have same (p : Ptr) (fit : Fits p)
      (sep : p.toNat+16 ≤ ctx.toNat+432 ∨ ctx.toNat+464 ≤ p.toNat) :
      value t p = value s p := WideMemory.unchanged fit (fun j _ _ => out.keep j (by omega))
  have px : (risk+135).toNat = risk.toNat+135 := u64_add_ofNat_toNat_noWrap (k:=135) (by omega)
  have rt : (risk+177).toNat = risk.toNat+177 := u64_add_ofNat_toNat_noWrap (k:=177) (by omega)
  have keep : Tail s t (ctx.toNat+464) := ⟨fun j hi => out.keep j (.inr hi),out.level,out.quiet⟩
  have pxEq : (t.readU64 (risk+135)).toNat = price x := by
    rw [keep.word (by omega) (by omega),f.px]
  have rtEq : (t.readU16 (risk+177)).toNat = x.initial.toNat := by
    rw [CollectMargin.half keep (by omega) (by omega),f.rate]
  have := off.l
  refine ⟨⟨?_,?_,?_,?_,pxEq,rtEq⟩,?_⟩
  · exact (same _ (by unfold Fits;omega) (by omega)).trans f.basis
  · exact (same _ (by unfold Fits;omega) (by omega)).trans f.trade
  · exact (same _ (by unfold Fits;omega) (by omega)).trans f.fund
  · exact (same _ (by unfold Fits;omega) (by omega)).trans f.debt
  · exact (same _ off.fits.2.2 (by omega)).trans old

end Program.LaneCashMirror
