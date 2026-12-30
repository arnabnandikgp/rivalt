import CollectMargin
import CollectLoss

namespace Program.CollectScratch
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory GovernInput FundScratch
open WideDivide (pack)
open CollectContribution CollectPortfolio

/-! Orders the two 16-byte temporaries, the three totals and the
live row inputs. The two account buffers need not be adjacent. -/
structure Area (ctx slot r a : Ptr) : Prop where
  row : ctx.toNat+128 ≤ r.toNat
  slotAbove : r.toNat+64 ≤ slot.toNat
  riskAbove : r.toNat+64 ≤ a.toNat
  slotEnd : slot.toNat+76 ≤ 2^64
  riskEnd : a.toNat+243 ≤ 2^64

structure Fields (s : SvmState) (slot r a : Ptr) (x : Row) : Prop where
  basis : value s (slot+12) = pack x.leg.basis
  trade : value s (r+16) = pack (settled x).trading
  fund : value s (r+32) = pack (settled x).funding
  debt : value s (r+48) = pack (due x)
  px : (s.readU64 (a+135)).toNat = price x
  rate : (s.readU16 (a+177)).toNat = x.initial.toNat

structure Offsets (ctx : Ptr) : Prop where
  endPos : ctx.toNat+128 ≤ 2^64
  d : (ctx+80).toNat = ctx.toNat+80
  m : (ctx+96).toNat = ctx.toNat+96
  l : (ctx+112).toNat = ctx.toNat+112

variable {s t : SvmState} {ctx r slot a p : Ptr} {x : Row}

theorem offsets (h : Area ctx slot r a) : Offsets ctx := by
  obtain ⟨_,_,_,_,_⟩ := h
  exact ⟨by omega,u64_add_ofNat_toNat_noWrap (k := 80) (by omega),
    u64_add_ofNat_toNat_noWrap (k := 96) (by omega),u64_add_ofNat_toNat_noWrap (k := 112) (by omega)⟩

theorem Offsets.fits (o : Offsets ctx) : Fits (ctx+80) ∧ Fits (ctx+96) ∧ Fits (ctx+112) := by
  obtain ⟨_,_,_,_⟩ := o
  unfold Fits;omega

theorem cells (h : Area ctx slot r a) (f : Fields s slot r a x) (lo : p.toNat+16 ≤ ctx.toNat)
    (keep : ∀ j : Ptr, ctx.toNat+128 ≤ j.toNat → t.mem j = s.mem j) :
    CollectMark.Sources t p slot r x := by
  obtain ⟨_,_,_,_,_⟩ := h
  have b : (slot+12).toNat = slot.toNat+12 := u64_add_ofNat_toNat_noWrap (k := 12) (by omega)
  have c : (r+16).toNat = r.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have d : (r+32).toNat = r.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  have same (v : Ptr) (low : ctx.toNat+128 ≤ v.toNat) (fit : Fits v) : value t v = value s v :=
    unchanged fit (fun j i _ => keep j (by omega))
  refine ⟨(same _ (by omega) (by unfold Fits;omega)).trans f.basis,
    (same _ (by omega) (by unfold Fits;omega)).trans f.trade,
    (same _ (by omega) (by unfold Fits;omega)).trans f.fund,?_,?_,?_⟩
  all_goals exact ⟨by unfold Fits;omega,by omega⟩

theorem prices (h : Area ctx slot r a) (f : Fields s slot r a x)
    (tail : Tail s t (ctx.toNat+128)) :
    (t.readU64 (a+135)).toNat = price x ∧ (t.readU16 (a+177)).toNat = x.initial.toNat := by
  obtain ⟨_,_,_,_,_⟩ := h
  have one : (a+135).toNat = a.toNat+135 := u64_add_ofNat_toNat_noWrap (k := 135) (by omega)
  have two : (a+177).toNat = a.toNat+177 := u64_add_ofNat_toNat_noWrap (k := 177) (by omega)
  rw [tail.word (by omega) (by omega),CollectMargin.half tail (by omega) (by omega)]
  exact ⟨f.px,f.rate⟩

end Program.CollectScratch
