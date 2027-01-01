import LaneCashPriorImage

namespace Program.LaneCashPriorIdle
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPrior (origin orders shard witness)
open LaneCashPayRun (Refusal)
open LaneCashIdle (inactive)
open CollectSequence (bind)
open Governance (Env)
open TickMemberTag (tag)
open ReleaseChanged (present)
open LaneCashPast (sound remove)
open LaneCashOrigin (Source sized)
open Venue.Release (leg)
open LaneCashPriorImage (category matchesTag Built)
variable {s t : SvmState} {ctx ip r layout : Ptr} {a : Accounts} {rows : List Raw} {e : Env}

theorem model (off : inactive a) :
    LaneCashPrior.valid e a rows ↔ sound a ∧ shard a < read a.layout.data 54 2 ∧ matchesTag a := by
  have eq : witness e a rows = true ↔ matchesTag a := by
    cases active : orders a
    · have flat : (leg a.position).q = 0 := off.resolve_left (by simp [active])
      have zero : (origin a).q = 0 := flat
      simp [witness,active,zero,matchesTag,category,tag,flat] <;> grind only
    · simp [witness,active,matchesTag,category,tag] <;> grind only
  simp only [LaneCashPrior.valid,Bool.and_eq_true,decide_eq_true_eq,eq,sound,and_assoc]

theorem width (off : inactive a) : sized a := by
  intro no nz
  exact False.elim (nz (off.resolve_left (by simp [no])))

theorem skipped (off : inactive a) :
    category a ≠ 1 := by
  simp only [category,tag]
  cases active : orders a
  · have flat : (leg a.position).q = 0 := off.resolve_left (by simp [active])
    simp [flat]
  · simp

theorem image (off : inactive a) (im : Built s t ctx ip layout a) :
    TickMemberFrame.Frame s t (ctx+240) 0 ∧ present t (ctx+240) = false := by
  have kind : t.readU8 (ctx+240) = category a := (TickMemberTag.classification im).1
  refine ⟨?_,by rw [present,kind];exact Bool.eq_false_iff.mpr (mt beq_iff_eq.mp (skipped off))⟩
  have rep := im.2
  cases active : orders a
  · have flat : (leg a.position).q = 0 := off.resolve_left (by simp [active])
    simp only [active,Bool.false_eq_true,ite_false,flat,ite_true] at rep
    exact rep.1
  · simp only [active,ite_true] at rep
    exact rep.1

theorem decision (h : Source s ctx ip r layout a) (ok : sound a) (off : inactive a) :
    (matchesTag a ∧ ∃ t, Tick.before ctx r ip layout s = .ok () t ∧
      TickMemberFrame.Frame s t (ctx+240) 0 ∧ present t (ctx+240) = false) ∨
    (¬matchesTag a ∧ Refusal s (Tick.before ctx r ip layout)) := by
  rcases LaneCashPriorImage.decision h ok (width off) with ⟨_,t,run,im⟩|⟨bad,_⟩
  · have step := LaneCashPriorImage.header h run im
    have fixed := image off im
    by_cases yes : matchesTag a
    · refine Or.inl ⟨yes,t,?_,fixed⟩
      unfold matchesTag at yes
      rw [step,ite_eq_left yes,ite_eq_right (skipped off)]
    · refine Or.inr ⟨yes,6023,t,?_,fixed.1.quiet⟩
      unfold matchesTag at yes
      rw [step,ite_eq_right yes]
  · exact False.elim (bad (Or.inl off))

theorem noRemoval (skip : present t (ctx+240) = false) :
    remove ctx t = .ok () t := by
  rw [remove,bind (show loadU8 (ctx+240) 0 t = .ok (t.readU8 (ctx+240)) t by
    simp only [loadU8,rawLoadU8,UInt64.add_zero])]
  unfold present at skip
  rw [skip];rfl

end Program.LaneCashPriorIdle
