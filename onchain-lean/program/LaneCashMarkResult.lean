import LaneCashMark

namespace Program.LaneCashMarkResult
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

open LaneCashMark (Inputs Output)
open LaneCashMove (Funds)
open LaneCashDebt (charge used)
variable {m : Funds}

theorem run (h : Inputs s ctx ip risk size rate neg x p) :
    ∃ t, LaneCashRisk.mark ctx ip risk size rate neg s = .ok () t ∧ Output s t ctx x p := by
  let q := s.stackSp-48
  let raw := s.readU64 (risk+135)
  have read : loadU64 risk 135 s = .ok raw s := rfl
  have alloc : stackAlloc 48 s = .ok q {s with stackSp := q} := rfl
  have depth : q.toNat+48 = s.stackSp.toNat := by
    have room := h.space
    unfold q
    rw [UInt64.toNat_sub_of_le s.stackSp 48 (UInt64.le_iff_toNat_le.mpr room),
      show (48:Ptr).toNat = 48 by rfl]
    omega
  have low := h.below
  obtain ⟨u,save,out⟩ := LaneCashMirror.run (s:={s with stackSp := q})
    h.layout h.admitted raw h.fields.px h.index
  obtain ⟨f,zero⟩ := LaneCashMirror.inputs h.layout out
    ⟨h.fields.basis,h.fields.trade,h.fields.fund,h.fields.debt,h.fields.px,h.fields.rate⟩ h.old
  obtain ⟨t,op,net⟩ := LaneCashNet.run (q:=q) (LaneCashValuation.area h.layout)
    h.admitted h.count raw h.fields.px f h.sign h.read h.bound (by omega) zero
  refine ⟨t,?_,LaneCashMark.combine h depth out net⟩
  rw [LaneCashMark.split,CollectSequence.bind read,CollectSequence.bind alloc,
    CollectSequence.bind save,op]

theorem totals (h : Inputs s ctx ip risk size rate neg x p) (out : Output s t ctx x p)
    (cash : (s.readU64 (ip+45)).toNat = m.cash)
    (held : (s.readU64 (ip+137)).toNat = p.reservedCash)
    (cost : (s.readU64 (ctx+144)).toNat = charge (due x).toNat m.fraction)
    (rest : (s.readU64 (ctx+464)).toNat + used (due x).toNat m.fraction = m.fraction) :
    LaneCashBound.Totals t ctx ip m x p := by
  have low := h.below
  obtain ⟨_,_,_,_⟩ := h.layout
  have a : (ip+45).toNat = ip.toNat+45 := u64_add_ofNat_toNat_noWrap (k:=45) (by omega)
  have b : (ip+137).toNat = ip.toNat+137 := u64_add_ofNat_toNat_noWrap (k:=137) (by omega)
  have c : (ctx+144).toNat = ctx.toNat+144 := u64_add_ofNat_toNat_noWrap (k:=144) (by omega)
  have d : (ctx+464).toNat = ctx.toNat+464 := u64_add_ofNat_toNat_noWrap (k:=464) (by omega)
  have keep (q : Ptr) (hi : q.toNat+8 ≤ 2^64) (above : ctx.toNat+128 ≤ q.toNat)
      (sep : q.toNat+8 ≤ ctx.toNat+432 ∨ ctx.toNat+464 ≤ q.toNat) :
      t.readU64 q = s.readU64 q :=
    MemBytes.readU64_of_mem_eq hi (fun j _ _ => out.keep j (by omega) (.inr (by omega)) (by omega))
  refine ⟨?_,?_,?_,?_,out.initial,out.stress,out.loss⟩
  · rw [keep _ (by omega) (by omega) (by omega),cash]
  · rw [keep _ (by omega) (by omega) (by omega),held]
  · rw [keep _ (by omega) (by omega) (by omega),cost]
  · rw [keep _ (by omega) (by omega) (by omega),rest]

end Program.LaneCashMarkResult
