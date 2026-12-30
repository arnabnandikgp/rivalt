import LaneCashLocation

namespace Program.LaneCashIndex
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPrior (origin orders generation)
open LaneCashPayRun (Refusal)
open LaneCashIdle (inactive)
open CollectSequence (bind refused)
open Governance (Env field)
open TickMemberTag (tag)
open LaneCashPast (sound)
open LaneCashOrigin (Source sized original)
open Venue.Release (leg)
open LaneCashPriorImage (loc range category Built)
open TickPriorPage (matchesRecord loaded)
open TickLocationImage (locationBytes)
open TickMemberActive (Fields)
open TickLocate (valid)
variable {s t v : SvmState} {ctx ip r layout dst : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {location : Venue.Tick.Location}

def liveTag (a : Accounts) :=
  0 < generation a ∧ field a.execution 81 27 = Venue.Tick.location (loc a) (generation a)

structure Indexed (s t : SvmState) (ctx ip r layout : Ptr) (a : Accounts) : Prop where
  source : Source s ctx ip r layout a
  active : ¬inactive a
  ok : sound a
  width : sized a
  range : valid (loc a)
  header : liveTag a
  image : Built s t ctx ip layout a
  frame : TickMemberFrame.Frame s t (ctx+240) 96
  fields : Fields t (ctx+240) (origin a)
  bytes : BytesAt t (ctx+240) (locationBytes (loc a))
  record : BytesAt t r a.execution.data
  step : Tick.before ctx r ip layout s = loaded ctx r (ctx+240) t

theorem live (on : ¬inactive a) :
    orders a = false ∧ (leg a.position).q ≠ 0 ∧ category a = 1 := by
  have off : orders a = false := Bool.eq_false_iff.mpr (fun yes => on (.inl yes))
  have nz : (leg a.position).q ≠ 0 := fun zero => on (.inr zero)
  exact ⟨off,nz,by simp [category,tag,off,nz]⟩

theorem prior (ok : LaneCashPrior.valid e a rows) (on : ¬inactive a) :
    sound a ∧ sized a ∧ valid (loc a) ∧ liveTag a := by
  obtain ⟨off,nz,_⟩ := live on
  obtain ⟨_,_,pos,code,_,_,_,found,_⟩ := LaneCashPrior.live ok off nz
  have input := (Bool.and_eq_true _ _ |>.mp ((Bool.and_eq_true _ _ |>.mp ok).1)).1
  exact ⟨(Bool.and_eq_true _ _).mp input,LaneCashOrigin.size ok,
    LaneCashPlacement.findFit found,pos,code⟩

theorem fields (h : Source s ctx ip r layout a) (on : ¬inactive a) (im : Built s t ctx ip layout a) :
    TickMemberFrame.Frame s t (ctx+240) 96 ∧ Fields t (ctx+240) (origin a) ∧
    BytesAt t (ctx+240) (locationBytes (loc a)) ∧ BytesAt t r a.execution.data := by
  obtain ⟨off,nz,_⟩ := live on
  have rep := im.2
  simp only [off,Bool.false_eq_true,ite_false,ite_eq_right nz,original h,h.width] at rep
  have above := h.below
  have sep := h.apart
  have endAt := h.after
  have cap := r.toNat_lt
  have dst : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  exact ⟨rep.1,rep.2.1,rep.2.2,FundEvent.move h.record
    (fun j _ _ => rep.1.keep j (by omega) (.inr (by omega)))⟩

theorem produced (h : Source s ctx ip r layout a) (ok : sound a) (on : ¬inactive a)
    (e : Env) (rows : List Raw) :
    (∃ t, Indexed s t ctx ip r layout a ∧ LaneCashPriorImage.make ctx ip layout s s = .ok () t) ∨
    (¬LaneCashPrior.valid e a rows ∧ Refusal s (Tick.before ctx r ip layout)) := by
  by_cases wd : sized a
  · rcases LaneCashPriorImage.decision h ok wd with ⟨fit,t,run,im⟩|⟨bad,no⟩
    · have range := fit.resolve_left on
      obtain ⟨fr,words,bytes,record⟩ := fields h on im
      have tagEq := (live on).2.2
      have step := LaneCashPriorImage.header h run im
      have same := LaneCashLocation.agreement (location:=loc a) record h.shape.execution
      have gate := TickPriorPage.guard bytes r
      by_cases yes : liveTag a
      · obtain ⟨tag,matchRec⟩ := same.mpr yes
        refine Or.inl ⟨t,⟨h,on,ok,wd,range,yes,im,fr,words,bytes,record,?_⟩,run⟩
        rw [step,tagEq,tag]
        simp only [show (1:UInt8) = 2 ↔ False by decide,true_and,false_implies,
          ite_true,TickPriorPage.splitOp,bind (gate.1 matchRec)]
      · refine Or.inr ⟨fun v => yes (prior v on).2.2.2,6023,t,?_,fr.quiet⟩
        by_cases tag : byte a.execution 81 = 1
        · have bad : ¬matchesRecord t r (loc a) := fun y => yes (same.mp ⟨tag,y⟩)
          rw [step,tagEq,tag]
          simp only [show (1:UInt8) = 2 ↔ False by decide,true_and,false_implies,
            ite_true,TickPriorPage.splitOp,refused (gate.2 bad)]
        · rw [step,tagEq,ite_eq_right (fun x => tag x.1.symm)]
    · exact Or.inr ⟨fun v => bad (Or.inr (prior v on).2.2.1),no⟩
  · exact Or.inr ⟨fun v => wd (prior v on).2.1,LaneCashInvalidWidth.invalid h ok wd⟩

theorem decision (h : Source s ctx ip r layout a) (ok : sound a) (on : ¬inactive a)
    (e : Env) (rows : List Raw) :
    (∃ t, Indexed s t ctx ip r layout a) ∨
    (¬LaneCashPrior.valid e a rows ∧ Refusal s (Tick.before ctx r ip layout)) := by
  rcases produced h ok on e rows with ⟨t,idx,_⟩|no
  · exact Or.inl ⟨t,idx⟩
  · exact Or.inr no

end Program.LaneCashIndex
