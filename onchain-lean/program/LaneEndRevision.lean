import LaneEndCounter

namespace Program.LaneEndRevision
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndFrame
variable {d : Loc} {x : Raw}

open LaneEndCounter

def allowed (ma lane : Raw) := fits ma 101 ∧ fits lane 158 ∧ fits lane 166

def updated (lane : Raw) := next (next lane 158) 166

theorem last (size : lane.data.length = 191) :
    fits (next lane 158) 166 ↔ fits lane 166 := by
  unfold fits next
  rw [LaneEndField.same (by omega) (.inr (by decide))]

theorem receipt (f : Frame s t d ma lane pos) :
    (allowed ma lane ∧ ∃ post, LaneEndSteps.revisions d.m d.l t = .ok () post ∧
      Frame s post d (next ma 101) (updated lane) pos) ∨
    (¬allowed ma lane ∧ ∃ post, LaneEndSteps.revisions d.m d.l t = .err 6010 post ∧
      traceOf post = traceOf s) := by
  unfold LaneEndSteps.revisions
  rcases bump (i:=101) f.margin (by decide) with ⟨one,t1,a,am⟩|⟨bad,err⟩
  · have g := margin f am (size f.margin (by decide))
    rcases bump (i:=158) g.book (by decide) with ⟨two,t2,b,bl⟩|⟨bad,err⟩
    · have h := book g bl (size g.book (by decide))
      rcases bump (i:=166) h.book (by decide) with ⟨three,t3,c,cl⟩|⟨bad,err⟩
      · exact .inl ⟨⟨one,two,(last f.book.size).mp three⟩,t3,(MakerClock.bind a _).trans ((MakerClock.bind b _).trans c),book h cl (size h.book (by decide))⟩
      · exact .inr ⟨fun ok => bad ((last f.book.size).mpr ok.2.2),t2,(MakerClock.bind a _).trans ((MakerClock.bind b _).trans err),h.quiet⟩
    · exact .inr ⟨fun ok => bad ok.2.1,t1,(MakerClock.bind a _).trans (fail err _),g.quiet⟩
  · exact .inr ⟨fun ok => bad ok.1,t,fail err _,f.quiet⟩

end Program.LaneEndRevision
