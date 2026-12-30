import TickOldCell

namespace Program.TickPriorReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage Governance Portfolio
open CollectTable CollectView TickMemberRead TickBefore TickPriorPage TickOldCell

/-! Once membership has been computed from the position, invalid
record fields and missing pages still stop before the debt decision. -/
variable {s t : SvmState} {ctx rec p layout width : Ptr} {e : Env} {r l a raw : Raw}
    {x : Row} {xs : List Raw} {used : List Key} {k : Key}
    (h : TickBefore.Inputs s ctx rec p layout width raw x)
    (made : TickBefore.make ctx p (word raw 45) width s = .ok () t)
    (record : current s rec raw x) (live : orders raw = false ∧ x.leg.q ≠ 0)
    (lookup : TickVisit.Inputs (saved t ctx rec) ctx rec (ctx+240) e r l
      (location raw x width) xs used k)

include h made live in
theorem quantity : TickInspect.signLot t (ctx+240) = x.leg.q ∧
    t.stackSp.toNat+96 = s.stackSp.toNat := by
  have fields := ((TickMemberImage.decision (original h.pos h.widthOk)
    (word raw 45)).2.2.1 t made).2
  simp only [live.1,Bool.false_eq_true,ite_false,ite_eq_right live.2] at fields
  have qty : WideMemory.value t (ctx+240+27) = WideDivide.pack x.leg.q := fields.2.1.qty
  have size := CollectContribution.size h.pos.valid
  exact ⟨by rw [TickInspect.signLot,qty,FundSigned.representable _ (by omega)],fields.1.level⟩

include h made record live lookup in
theorem absent (ok : matchesRecord t rec (location raw x width)) (miss : RiskWire.lookup xs k = none) :
    ∃ u, Tick.before ctx rec p layout s = .err 6022 u := by
  rw [(TickPriorPage.prior h made record live).1 ok]
  exact (TickOldCell.missing lookup miss).2

include h made record live lookup in
theorem indexed (sel : RiskWire.lookup xs k = some a) (sz : a.data.length = 4393)
    (window : ∀ acc, GovernInput.Image (input (saved t ctx rec)) acc a → acc.toNat+4481 < 2^64)
    (stack : 336 ≤ s.stackSp.toNat) :
    ∃ acc v, GovernInput.Image (input v) acc a ∧ View v ctx xs (k :: used) ∧
      Effect (saved t ctx rec) v ctx 240 ∧
      ∀ u, Tick.before ctx rec p layout s = .ok () u ↔
        matchesRecord t rec (location raw x width) ∧
        TickOldCell.prior e r l (location raw x width) xs a x.leg.q (read r.data 100 8) ∧
        u = v.writeU64 (ctx+416) (AccountView.dataPtr acc) := by
  obtain ⟨qty,level⟩ := quantity h made live
  have off : (location raw x width).offset < 64 := (Venue.Tick.splitTick ..).1
  have sep := h.sep
  have cap := h.endRec
  have hi : ctx.toNat+432 ≤ 2^64 := by omega
  have base : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have tailPos : (ctx+240+19).toNat = (ctx+240).toNat+19 :=
    u64_add_ofNat_toNat_noWrap (k := 19) (by omega)
  have fieldPos : (rec+100).toNat = rec.toNat+100 := u64_add_ofNat_toNat_noWrap (k := 100) (by omega)
  have wordEq : (saved t ctx rec).readU64 (rec+100) = t.readU64 (rec+100) :=
    MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)
  have gen : ((saved t ctx rec).readU64 (rec+100)).toNat = read r.data 100 8 :=
    read64 lookup.recData 100 (by rw [lookup.recSize];decide)
  rw [wordEq] at gen
  obtain ⟨acc,v,im,view,eff,res⟩ := TickOldCell.found lookup sel sz window off (by omega) hi
  refine ⟨acc,v,im,view,eff,?_⟩
  intro u
  have cond := TickPriorPage.prior h made record live
  by_cases yes : matchesRecord t rec (location raw x width)
  · rw [cond.1 yes,res,qty,gen,and_iff_right yes]
  · rw [cond.2 yes]
    simp [yes]

end Program.TickPriorReceipt
