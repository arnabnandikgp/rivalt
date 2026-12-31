import PlacementMemberSource

namespace Program.PlacementMemberWidth
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind refused)
open TickMemberWeight (Words member)
open TickMemberFrame (Separate)
open TickMemberRead (orders)
open Venue.Release (leg)
open WideMemory (value Fits)
open WideDivide (pack)
variable {s t u v w : SvmState} {ctx ip r l dst q cash fraction scale : Ptr} {raw : Raw}

open PlacementMemberSource (Source Sized inputs)
open TickMemberFunds (allowed)
open TickMemberImage (LocationOK Image)
open TickMemberTag (tag)

theorem liveWidth (op : TickMemberLive.live dst ip r q cash fraction scale s = .ok () t) :
    0 < scale.toNat ∧ scale.toNat ≤ 10^15 := by
  rw [TickMemberLive.live,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨_,_,call⟩ := op
  rw [Tick.locate,bind_ok_iff,OwnerContext.one] at call
  obtain ⟨_,check,_⟩ := call
  rw [require_ok_iff,Bool.and_eq_true,decide_eq_true_eq,decide_eq_true_eq,
    gt_iff_lt,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le] at check
  exact check.1

theorem necessary (h : Source s ctx ip raw)
    (op : Tick.memberImage (ctx+240) ip (ip+81) cash scale s = .ok () t) :
    Sized raw scale := by
  intro pending nonzero
  have ok : allowed cash (s.readU64 (ip+149)) := by
    apply Classical.byContradiction
    intro bad
    rw [TickMemberRoute.invalid _ _ _ _ _ _ bad] at op
    contradiction
  have above := h.low
  have sep := h.apart
  have endAt := h.data.fits
  have len := h.size
  have d : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have order : (ip+145).toNat = ip.toNat+145 := u64_add_ofNat_toNat_noWrap (k:=145) (by omega)
  obtain ⟨u,clear,out⟩ := TickMemberClear.run s (by omega : (ctx+240).toNat+83 ≤ 2^64) cash
  have stable : u.readU32 (ip+145) = s.readU32 (ip+145) := by
    apply MemBytes.readU32_of_mem_eq (by omega)
    intro j lo hi
    exact out.frame.keep j (by omega) (by omega)
  obtain ⟨q,num,_⟩ := LaneCashMemberWords.qty raw h.size h.data
  change (s.readU32 (ip+145) != 0) = orders raw at num
  rw [TickMemberRoute.route clear ok rfl rfl stable,TickMemberRoute.branch,num,pending] at op
  simp only [Bool.false_eq_true,ite_false,TickMemberImage.zero,q,nonzero] at op
  exact liveWidth op

def Eligible (raw : Raw) (cash fraction scale : Ptr) :=
  Sized raw scale ∧ allowed cash fraction ∧ LocationOK (leg raw) cash fraction scale (orders raw)

theorem decision (h : Source s ctx ip raw) :
    let step := Tick.memberImage (ctx+240) ip (ip+81) cash scale s
    ((∃ t, step = .ok () t) ↔ Eligible raw cash (s.readU64 (ip+149)) scale) ∧
    (∀ t, step = .ok () t →
      Image s t (ctx+240) cash (s.readU64 (ip+149)) scale (leg raw) (orders raw)) := by
  refine ⟨⟨?_,?_⟩,?_⟩
  · rintro ⟨t,op⟩
    have size := necessary h op
    exact ⟨size,(TickMemberImage.decision (inputs h size) cash).2.2.2.mp ⟨t,op⟩⟩
  · rintro ⟨size,rest⟩
    exact (TickMemberImage.decision (inputs h size) cash).2.2.2.mpr rest
  · intro t op
    exact (TickMemberImage.decision (inputs h (necessary h op)) cash).2.2.1 t op

end Program.PlacementMemberWidth
