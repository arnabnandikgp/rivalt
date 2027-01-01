import CohortCloseDrawWrite

namespace Program.CohortCloseDrawEffect
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open CohortCloseRule (header)
open CohortCloseView (width)
open CohortCloseSettlement (drawn)
open AccountView (dataPtr)
open FlatDefaultRule (source custody)
open CohortCloseFinishStep (retain)
open FlatDefaultToken (Called)
variable {q : CohortCloseWire.Slots} {b : CohortCloseRule.Bundle} {k : CohortClosePlan.Quote}
variable {s t u v : SvmState} {p : Ptr} {rt : StartRule.Runtime} {i : Nat}
open CohortCloseDrawInput (Space)
open CohortCloseDrawCall (Moved signed pay)
open CohortCloseDrawWrite (Steps)

structure Written (s t : SvmState) (q : CohortCloseWire.Slots) (b : CohortCloseRule.Bundle)
    (k : CohortClosePlan.Quote) : Prop where
  i : BytesAt t (dataPtr q.i) (drawn b k).i.raw.data
  j : BytesAt t (dataPtr q.j) (drawn b k).j.raw.data
  v : BytesAt t (dataPtr q.v) (drawn b k).v.raw.data
  w : BytesAt t (dataPtr q.w) (drawn b k).w.raw.data
  call : Called s t 416 (pay b k) (signed s b)
  frame : ∀ p : Ptr, s.stackSp.toNat ≤ p.toNat →
    ¬inSpanNat (dataPtr q.i) b.i.raw.data.length p →
    ¬inSpanNat (dataPtr q.j) b.j.raw.data.length p →
    ¬inSpanNat (dataPtr q.v) b.v.raw.data.length p →
    ¬inSpanNat (dataPtr q.w) b.w.raw.data.length p → t.mem p = s.mem p

theorem later (mv : Called s t 416 (pay b k) (signed s b))
    (quiet : traceOf u = traceOf t) (level : u.stackSp = t.stackSp) :
    Called s u 416 (pay b k) (signed s b) := by
  simp only [traceOf,Prod.mk.injEq] at quiet
  obtain ⟨inv,req,trace,calls,hit⟩ := mv.calls
  exact ⟨quiet.2.2.1.trans mv.logs,by rw [level,mv.level],
    ⟨inv,req,quiet.2.2.2.1.trans trace,quiet.2.2.2.2.1.trans calls,hit⟩,mv.signed⟩

theorem effect (sp : Space q b) (hd : header rt b) (nz : k.draw ≠ 0) (mv : Moved s t q b k)
    (steps : Steps t v q b k) : Written s v q b k := by
  obtain ⟨u,j,i⟩ := steps
  have left : BytesAt t (dataPtr q.v) (put b.v.raw.data 64 (encode 8 (source b.cash-k.draw))) :=
    mv.1.source
  have right : BytesAt t (dataPtr q.w) (put b.w.raw.data 64 (encode 8 (custody b.cash+k.draw))) :=
    mv.1.custody
  have lv := (overwrite b.v.raw.data (encode 8 (source b.cash-k.draw)) 64
    (by rw [Wire.width];exact Nat.le_trans (by decide : 72 ≤ 165) (width hd).v)).1
  have lw := (overwrite b.w.raw.data (encode 8 (custody b.cash+k.draw)) 64
    (by rw [Wire.width];exact Nat.le_trans (by decide : 72 ≤ 165) (width hd).w)).1
  refine ⟨?_,?_,?_,?_,later mv.2 (i.out.quiet.trans j.out.quiet) (i.level.trans j.level),?_⟩
  · rw [drawn,ite_eq_right nz];exact i.out.data
  · rw [drawn,ite_eq_right nz];exact retain (m:=CohortCloseSettlement.journal b k) i j.out.data (by rw [j.len];exact sp.sep.swap)
  · rw [drawn,ite_eq_right nz]
    have a := retain j left (by rw [lv];exact sp.j.1)
    have y := retain i a (by rw [lv];exact sp.i.1)
    exact y
  · rw [drawn,ite_eq_right nz]
    have a := retain j right (by rw [lw];exact sp.j.2)
    have y := retain i a (by rw [lw];exact sp.i.2)
    exact y
  · intro p hi noI noJ noV noW
    rw [i.out.frame _ (by rw [i.len];exact noI),j.out.frame _ (by rw [j.len];exact noJ)]
    exact mv.1.keep _ hi noV noW

end Program.CohortCloseDrawEffect
