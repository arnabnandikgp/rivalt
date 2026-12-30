import LaneCashChain
import LaneEndCounter

namespace Program.LaneCashRevisions
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
open LaneCashPayRun (Refusal)
open CollectSequence (bind refused)
open LaneCashProvisional (root Shape)
open LaneCashOutcome (margin)
open LaneCashEvents (first laneRevision marginRevision)
open LaneEndCounter (fits next)
open LaneEndFrame (At preserve)
variable {s t u y : SvmState} {p m lp j : Ptr} {a : Accounts} {plan : Plan}
    {out : Venue.Tick.Change}

def run (lp m : Ptr) : SolanaM Unit := do
  Owner.bump lp 166
  Owner.bump m 101

def book (a : Accounts) := next a.lane 166

theorem held (h : Shape a) (plan : Plan) :
    read (root a plan).data 101 8 = read a.margin.data 101 8 :=
  LaneEndField.same (by rw [h.margin];decide) (.inr (by decide))

theorem finalMargin (h : Shape a) (plan : Plan) :
    next (root a plan) 101 = margin a plan := by
  rw [next,held h]
  rfl

theorem allowed (h : Shape a) (plan : Plan) : LaneCashHost.room a = true ↔
    fits a.lane 166 ∧ fits (root a plan) 101 := by
  simp only [LaneCashHost.room,laneRevision,marginRevision,fits,held h,
    Bool.and_eq_true]
  exact and_congr ⟨of_decide_eq_true,decide_eq_true⟩ ⟨of_decide_eq_true,decide_eq_true⟩

theorem depth {i : Ptr} (op : Owner.bump p i s = .ok () t) : t.stackSp = s.stackSp := by
  rw [OwnerProof.bumpStep] at op
  split at op
  · contradiction
  · cases op;rfl

structure Advanced (s u : SvmState) (lp m : Ptr) (a : Accounts) (plan : Plan) : Prop where
  lane : At u lp 191 (book a)
  marginData : At u m 1698 (margin a plan)
  level : u.stackSp = s.stackSp
  trace : traceOf u = traceOf s
  keep : ∀ j, ¬inSpanNat lp 191 j → ¬inSpanNat m 1698 j → u.mem j = s.mem j

theorem decision (h : Shape a) (im : At s lp 191 a.lane)
    (ma : BytesAt s m (root a plan).data) (apart : m.toNat+1698 ≤ lp.toNat) :
    (LaneCashHost.room a = true ∧ ∃ u, run lp m s = .ok () u ∧ Advanced s u lp m a plan) ∨
    (LaneCashHost.room a = false ∧ Refusal s (run lp m)) := by
  have rule := allowed h plan
  have left : At s m 1698 (root a plan) := ⟨ma,LaneCashProvisional.ms h⟩
  rcases LaneEndCounter.bump (i:=166) im (by decide) with ⟨ok,t,op,write⟩|⟨bad,no⟩
  · have len := LaneEndCounter.size (i:=166) im (by decide)
    have rootAt := preserve (y:=next a.lane 166) left write len (Or.inl apart)
    have mid : At t lp 191 (book a) := ⟨write.data,len⟩
    have first : Owner.bump lp 166 s = .ok () t := op
    rcases LaneEndCounter.bump (i:=101) rootAt (by decide) with ⟨yes,u,op2,out⟩|⟨bad,no⟩
    · have sz := LaneEndCounter.size (i:=101) rootAt (by decide)
      rw [finalMargin h] at sz out
      have second : Owner.bump m 101 t = .ok () u := op2
      refine Or.inl ⟨rule.mpr ⟨ok,yes⟩,u,by rw [run,bind first,second],
        preserve (y:=margin a plan) mid out sz (Or.inr apart),⟨out.data,sz⟩,
        (depth second).trans (depth first),out.quiet.trans write.quiet,?_⟩
      intro j lane ma
      exact (out.frame j (by rw [sz];exact ma)).trans (write.frame j (by rw [len];exact lane))
    · have err : Owner.bump m 101 t = .err 6010 t := no
      exact Or.inr ⟨Bool.eq_false_iff.mpr (fun go => bad (rule.mp go).2),6010,t,
        by rw [run,bind first,err],write.quiet⟩
  · have err : Owner.bump lp 166 s = .err 6010 s := no
    exact Or.inr ⟨Bool.eq_false_iff.mpr (fun go => bad (rule.mp go).1),6010,s,refused err _,rfl⟩

end Program.LaneCashRevisions
