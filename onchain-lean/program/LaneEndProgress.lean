import LaneEndChoice

namespace Program.LaneEndProgress
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndFrame
variable {d : Loc} {x : Raw}

open LaneEndChoice LaneEndCounter

def parentOut (ma : Raw) (k : Bool) := next (if k then ma else parent ma) 101
def laneOut (lane : Raw) (k : Bool) := LaneEndRevision.updated (if k then claim lane else retired lane)
def posOut (pos : Raw) (k : Bool) := if k then pos else released pos
def allowed (ma lane pos : Raw) (k : Bool) :=
  (k = true ∨ LaneEndChoice.allowed ma pos) ∧ LaneEndRevision.allowed ma lane

def stage (d : Loc) (k : Bool) :=
  (if k then LaneEndSteps.keepClaim d.l else LaneEndSteps.retire d.m d.l d.p) >>=
    fun _ => LaneEndSteps.revisions d.m d.l

theorem refs (ms : ma.data.length = 1698) (ls : lane.data.length = 191) (k : Bool) :
    LaneEndRevision.allowed (if k then ma else parent ma) (if k then claim lane else retired lane) ↔
      LaneEndRevision.allowed ma lane := by
  have len : (set lane 190 1 2).data.length = 191 :=
    (LaneEndField.len (by omega)).trans ls
  cases k
  · simp only [LaneEndRevision.allowed,Bool.false_eq_true,ite_false,fits,parent,retired]
    rw [LaneEndField.same (by omega) (.inr (by decide)),
      LaneEndField.same (by omega) (.inl (by decide)),
      LaneEndField.same (by omega) (.inl (by decide))]
  · simp only [LaneEndRevision.allowed,ite_true,fits,claim]
    rw [LaneEndField.same (by omega) (.inr (by decide)),
      LaneEndField.same (by omega) (.inl (by decide)),
      LaneEndField.same (by omega) (.inr (by decide)),
      LaneEndField.same (by omega) (.inl (by decide))]

def Receipt (s t : SvmState) (d : Loc) (ma lane pos : Raw) (k : Bool) :=
  (allowed ma lane pos k ∧ ∃ post, stage d k t = .ok () post ∧
    Frame s post d (parentOut ma k) (laneOut lane k) (posOut pos k)) ∨
  (¬allowed ma lane pos k ∧ ∃ post, stage d k t = .err 6010 post ∧ traceOf post = traceOf s)

theorem after (f : Frame s t d ma lane pos) {k : Bool}
    (valid : k = true ∨ LaneEndChoice.allowed ma pos)
    (ok : (if k then LaneEndSteps.keepClaim d.l else LaneEndSteps.retire d.m d.l d.p) t = .ok () u)
    (g : Frame s u d (if k then ma else parent ma)
      (if k then claim lane else retired lane) (posOut pos k)) :
    Receipt s t d ma lane pos k := by
  have eq := refs f.margin.size f.book.size k
  rcases LaneEndRevision.receipt g with ⟨yes,v,done,out⟩|⟨bad,v,err,silent⟩
  · exact .inl ⟨⟨valid,eq.mp yes⟩,v,(MakerClock.bind ok _).trans done,out⟩
  · exact .inr ⟨fun good => bad (eq.mpr good.2),v,(MakerClock.bind ok _).trans err,silent⟩

theorem receipt (f : Frame s t d ma lane pos) (k : Bool) : Receipt s t d ma lane pos k := by
  cases k
  · rcases retire f with ⟨yes,v,ok,g⟩|⟨bad,v,err,quiet⟩
    · exact after (k:=false) f (.inr yes) ok g
    · exact .inr ⟨fun good => bad (good.1.resolve_left (by decide)),v,fail err _,quiet⟩
  · obtain ⟨v,ok,g⟩ := keep f
    exact after (k:=true) f (.inl rfl) ok g

end Program.LaneEndProgress
