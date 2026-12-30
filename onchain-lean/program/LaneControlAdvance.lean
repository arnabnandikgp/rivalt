import LaneControlTerms

namespace Program.LaneControlAdvance
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MakerDynamic (data name)
open GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
open MakerInitRule (part)
open LaneControlWire (payload)
variable {s t u v : SvmState} {r l b q : Ptr} {reg lane book : Raw} {msg : Bytes}

open LaneEndCounter (bump fits next)
open LaneControlDepth (room advance)

theorem step (im : LaneEndFrame.At s (dataPtr l) 191 lane) :
    (room lane ∧ ∃ u, LaneControl.advance l s = .ok () u ∧
       StoreImage.Updated s u (dataPtr l) (advance lane).data) ∨
    (¬ room lane ∧ ∃ v, LaneControl.advance l s = .err 6010 v ∧ traceOf v = traceOf s) := by
  have d : 158+8 ≤ lane.data.length := by rw [im.size];decide
  have same : read (next lane 158).data 166 8 = read lane.data 166 8 :=
    LaneEndField.same d (.inr (by decide))
  have eq : fits (next lane 158) 166 ↔ fits lane 166 := by rw [fits,same];rfl
  have both : next (next lane 158) 166 = advance lane := by rw [next,same];rfl
  rcases bump im (i:=158) (by decide) with ⟨dOk,t,one,updated⟩|⟨no,bad⟩
  · have first : LaneEndFrame.At t (dataPtr l) 191 (next lane 158) :=
      ⟨updated.data,LaneEndCounter.size im (by decide)⟩
    change Owner.bump (dataPtr l) 158 s = .ok () t at one
    rw [LaneControl.advance,MakerClock.bind one]
    rcases bump first (i:=166) (by decide) with ⟨sOk,u,two,final⟩|⟨no,bad⟩
    · left
      refine ⟨⟨dOk,eq.mp sOk⟩,u,two,?_⟩
      rw [←both]
      exact StoreImage.compose updated final (first.size.trans (LaneEndCounter.size first (by decide)).symm)
    · exact .inr ⟨fun h => no (eq.mpr h.2),t,bad,updated.quiet⟩
  · exact .inr ⟨fun h => no h.1,s,LaneEndCounter.fail bad _,rfl⟩

theorem success (im : LaneEndFrame.At s (dataPtr l) 191 lane)
    (ok : LaneControl.advance l s = .ok () u) :
    room lane ∧ StoreImage.Updated s u (dataPtr l) (advance lane).data := by
  rcases step im with ⟨yes,t,op,up⟩|⟨_,t,bad,_⟩
  · rw [op] at ok
    cases ok
    exact ⟨yes,up⟩
  · rw [bad] at ok
    contradiction

end Program.LaneControlAdvance
