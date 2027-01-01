import FlatDefaultRun

namespace Program.FlatDefaultEffect
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open FlatDefaultSpace (Space)
open FlatDefaultData (Data Width)
open FlatDefaultBudget (charges residues nfit rfit)
open FlatDefaultReserve (atom returned)
open FlatDefaultToken (Transfer Called Drawn Returned Service)
open FlatDefaultFrame (Stable stable refundInput)
open FlatDefaultPackets (returnPayment)
open FlatDefaultSeedsTable (payout)
open SweepFeesMath (plus minus)
open LaneEndSigns (wordNat)
open SweepFeesEligible (load)
open FundSpec (Spec)

open FlatDefaultMove (Paid)
open FlatDefaultDebt (low high)
open FlatDefaultReserve (difference)
open WideValue (join)
open WideMemory (value)
open SweepFeesEligible (requireStep)
open FlatDefaultLimits (sequence)

open FlatDefaultRows (Rows changed)
open FlatDefaultReserve (finish)
open FlatDefaultOffer (move)
open FlatDefaultPost (post)
open FlatDefaultEvent (emit)
open FlatDefaultRights (Conserved conserved)
open GovernInput (Frame)
open GovernEmit (Emits)
variable {z : SvmState}

open FlatDefaultSpace (ptr row)
open FlatDefaultRun (Effect)
open FlatDefaultFrame (outside)

def Calls (s t : SvmState) (b : Bundle) :=
  ∃ inv req, CashCall.Matches req (pay b) ∧
    ((refund b = 0 ∧ t.cpiTrace = s.cpiTrace ++ [inv] ∧ t.cpiCalls = s.cpiCalls ++ [req]) ∨
      (0 < refund b ∧ ∃ inv' req', CashCall.Matches req' (repay b) ∧
        t.cpiTrace = s.cpiTrace ++ [inv,inv'] ∧ t.cpiCalls = s.cpiCalls ++ [req,req']))

structure Written (s z : SvmState) (q : Slots) (b : Bundle) : Prop where
  images : ∀ i, i ∈ changed → BytesAt z (dataPtr (ptr q i)) (row (result b) i).raw.data
  frame : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → outside q b changed j → z.mem j = s.mem j
  logs : z.logs = (OwnerTriple.logged s [event b]).logs
  calls : Calls s z b
  packets : ∃ u, Frame s u 1704 ∧ Effect u z q b

theorem paid (h : Paid s t q b) : t.logs = s.logs ∧ Calls s t b := by
  obtain ⟨u,drawn,tail⟩ := h.steps
  obtain ⟨inv,req,trace,calls,hit⟩ := drawn.2.calls
  rcases tail with ⟨nil,rfl⟩|⟨due,back⟩
  · exact ⟨drawn.2.logs,inv,req,hit,.inl ⟨nil,trace,calls⟩⟩
  obtain ⟨inv',req',a,c,m⟩ := back.2.calls
  rw [trace,List.append_assoc] at a
  rw [calls,List.append_assoc] at c
  exact ⟨back.2.logs.trans drawn.2.logs,inv,req,hit,.inr ⟨due,inv',req',m,a,c⟩⟩

theorem original (im : Data s q msg b) (i : Nat) (lt : i < 19) :
    s.stackSp.toNat ≤ (dataPtr (ptr q i)).toNat := by
  rcases (show i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7 ∨ i = 8 ∨ i = 9 ∨ i = 10 ∨ i = 11 ∨ i = 12 ∨ i = 13 ∨ i = 14 ∨ i = 15 ∨ i = 16 ∨ i = 17 ∨ i = 18 by omega)
    with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
  · exact im.d.above
  · exact im.m.above
  · exact im.st.above
  · exact im.risk.above
  · exact im.ma.above
  · exact im.ip.above
  · exact im.layout.above
  · exact im.r.above
  · exact im.i.above
  · exact im.mint.above
  · exact im.a.above
  · exact im.v.above
  · exact im.l.above
  · exact im.x.above
  · exact im.w.above
  · exact im.pool.above
  · exact im.j.above
  · exact im.e.above
  · exact im.tok.above

theorem observed (pre : Frame s u 1704) (im : Data u q msg b) (h : Effect u z q b) :
    Written s z q b := by
  obtain ⟨v,w,op,rows,ev⟩ := h.steps
  have low := pre.level
  have high := rows.frame.stack
  obtain ⟨logs,calls⟩ := paid op
  have a := pre.trace
  have c := rows.trace
  have d := ev.trace
  simp only [traceOf,Prod.mk.injEq,OwnerTriple.logged] at a c d
  refine ⟨?_,?_,?_,?_,u,pre,h⟩
  · intro i mem
    have lo := original im i (rows.bound i mem)
    exact FundEvent.move (rows.get i mem).1 (fun j l _ => ev.keep _ (by omega))
  · intro j lo untouched
    exact (ev.keep j (by omega)).trans ((rows.frame.keep j (by omega) untouched).trans (pre.keep j lo))
  · simp only [OwnerTriple.logged,d.2.2.1,c.2.2.1,logs,a.2.2.1]
  · unfold Calls at *
    rw [d.2.2.2.1,d.2.2.2.2.1,c.2.2.2.1,c.2.2.2.2.1]
    rw [a.2.2.2.1,a.2.2.2.2.1] at calls
    exact calls

end Program.FlatDefaultEffect
