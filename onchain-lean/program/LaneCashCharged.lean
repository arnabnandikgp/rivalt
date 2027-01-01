import LaneCashCollected

namespace Program.LaneCashCharged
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

structure Result (s t : SvmState) (ctx : Ptr) (x : Row) (m : Funds) : Prop where
  position : Position t ctx x
  cost : (t.readU64 (ctx+144)).toNat = charge (due x).toNat m.fraction
  left : (t.readU64 (ctx+464)).toNat + used (due x).toNat m.fraction = m.fraction
  surplus : value t (ctx+224) = dust (due x).toNat m.fraction
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    (j.toNat < ctx.toNat+144 ∨ ctx.toNat+152 ≤ j.toNat) →
    (j.toNat < ctx.toNat+160 ∨ ctx.toNat+240 ≤ j.toNat) →
    (j.toNat < ctx.toNat+464 ∨ ctx.toNat+472 ≤ j.toNat) → t.mem j = s.mem j
  level : t.stackSp.toNat+32 = s.stackSp.toNat
  quiet : traceOf t = traceOf s

theorem bill (h : Source s ctx ip risk size rate neg x p m) (ok : valid x)
    (out : CollectNet.Output s u (ctx+160) x) (bound : CollectCharge.billed (due x).toNat < 2^64) :
    ∃ t, LaneCashRisk.splitDebt ctx (u.readU64 (ip+149)) u = .ok () t ∧ Result s t ctx x m := by
  have room := h.layout.lower
  have hi := h.layout.pos
  have endPos : ctx.toNat+472 ≤ 2^64 := by omega
  have pos := LaneCashCollected.read ok out
  obtain ⟨t,run,paid⟩ := LaneCashPayment.paid endPos pos.debt bound (u.readU64 (ip+149))
  rw [LaneCashCollected.fraction h out] at paid
  have a : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k:=160) (by omega)
  refine ⟨t,run,LaneCashCollected.copy pos endPos ?_,paid.debit,paid.remainder,paid.extra,
    ?_,by rw [paid.level,out.level],paid.quiet.trans out.trace⟩
  · intro j _ _
    exact paid.keep j (by omega) (by omega) (by omega)
  · intro j above one two three
    exact (paid.keep j one (by omega) three).trans
      (out.keep j above (by unfold inSpanNat;omega))

theorem above (h : Source s ctx ip risk size rate neg x p m) (r : Result s t ctx x m) :
    Tail s {t with stackSp := s.stackSp} (ctx.toNat+472) := by
  have := h.below
  exact ⟨fun j _ => r.keep j (by omega) (by omega) (by omega) (by omega),rfl,r.quiet⟩

theorem cash (h : Source s ctx ip risk size rate neg x p m) (r : Result s t ctx x m) :
    (t.readU64 (ip+45)).toNat = m.cash ∧ (t.readU64 (ip+137)).toNat = p.reservedCash := by
  have hi := h.layout.pos
  have lo := h.layout.lower
  have a : (ip+45).toNat = ip.toNat+45 := u64_add_ofNat_toNat_noWrap (k:=45) (by omega)
  have b : (ip+137).toNat = ip.toNat+137 := u64_add_ofNat_toNat_noWrap (k:=137) (by omega)
  have left : t.readU64 (ip+45) = s.readU64 (ip+45) := (above h r).word (by omega) (by omega)
  have held : t.readU64 (ip+137) = s.readU64 (ip+137) := (above h r).word (by omega) (by omega)
  rw [left,held,h.cash,h.held]
  trivial

theorem inputs (h : Source s ctx ip risk size rate neg x p m) (ok : valid x)
    (r : Result s t ctx x m) : LaneCashMark.Inputs t ctx ip risk size rate neg x p := by
  have lo := h.below
  have room := h.room
  have depth := r.level
  obtain ⟨_,_,_,_⟩ := h.layout
  have a : (ip+53).toNat = ip.toNat+53 := u64_add_ofNat_toNat_noWrap (k:=53) (by omega)
  have b : (ip+53+12).toNat = (ip+53).toNat+12 := u64_add_ofNat_toNat_noWrap (k:=12) (by omega)
  have c : (risk+181).toNat = risk.toNat+181 := u64_add_ofNat_toNat_noWrap (k:=181) (by omega)
  have d : (risk+135).toNat = risk.toNat+135 := u64_add_ofNat_toNat_noWrap (k:=135) (by omega)
  have e : (risk+177).toNat = risk.toNat+177 := u64_add_ofNat_toNat_noWrap (k:=177) (by omega)
  have g : (ctx+112).toNat = ctx.toNat+112 := u64_add_ofNat_toNat_noWrap (k:=112) (by omega)
  have keep := above h r
  have word (p : Ptr) (hi : ctx.toNat+472 ≤ p.toNat) (fit : Fits p) :
      value t p = value s p := WideMemory.unchanged fit (fun j _ _ => keep.keep j (by omega))
  have bs : FundSigned.signed (value s (ip+53+12)) = x.leg.basis := by rw [← h.read];rfl
  have px : t.readU64 (risk+135) = s.readU64 (risk+135) := keep.word (by omega) (by omega)
  have rt : t.readU16 (risk+177) = s.readU16 (risk+177) := by
    exact CollectMargin.half (t:={t with stackSp := s.stackSp}) keep (p:=risk+177) (by omega) (by omega)
  have z : value t (ctx+112) = value s (ctx+112) :=
    WideMemory.unchanged (by unfold Fits;omega)
      (fun j _ _ => r.keep j (by omega) (by omega) (by omega) (by omega))
  refine ⟨h.layout,by omega,by omega,ok,⟨?_,?_,?_,?_,by rw [px,h.px],by rw [rt,h.initial]⟩,
    ?_,z.trans h.old,h.count,h.sign,h.stress,h.bound⟩
  · exact (word _ (by omega) (by unfold Fits;omega)).trans (CollectPending.packed _ _ bs)
  · rw [UInt64.add_assoc,show (160:Ptr)+16 = 176 by decide,r.position.trading]
  · rw [UInt64.add_assoc,show (160:Ptr)+32 = 192 by decide,r.position.funding]
  · have low := (CollectContribution.bounds ok).1
    have top := (CollectContribution.bounds ok).2.1
    rw [UInt64.add_assoc,show (160:Ptr)+48 = 208 by decide,r.position.debt]
    unfold pack
    omega
  · exact (word _ (by omega) (by unfold Fits;omega)).trans (CollectPending.packed _ _ h.index)

end Program.LaneCashCharged
