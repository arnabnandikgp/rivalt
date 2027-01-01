import ReceiptMaterialRun
import ReceiptMaterialBank

namespace Program.ReceiptMaterialEffect
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptMaterialRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptMaterialWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
variable {z : SvmState}
open GovernInput (Frame)
open GovernEmit (Emits)
open ReceiptMaterialData (Data)
open ReceiptMaterialRows (changed)
open ReceiptMaterialSpace (ptr row)
open ReceiptMaterialFrame (outside)
open ReceiptMaterialRun (Effect)

/-- Every row written has its exact final image. All other account bytes are fixed.
Both events occur in order with the original CPI trace and return data. -/
structure Written (s z : SvmState) (q : Slots) (b : Bundle) : Prop where
  images : ∀ i, i ∈ changed b → BytesAt z (dataPtr (ptr q i)) (row (result b) i).raw.data
  frame : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → outside q b (changed b) j → z.mem j = s.mem j
  trace : traceOf z = traceOf (OwnerTriple.logged s [removed b,settled b])
  packets : ∃ u, Frame s u (ReceiptMaterialPrepare.total b) ∧ Effect u z q b

theorem original (im : Data s q msg b) (i : Nat) (lt : i < b.size) :
    s.stackSp.toNat ≤ (dataPtr (ptr q i)).toNat := by
  have := ReceiptMaterialInput.bounds b
  rcases (show i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7 ∨ i = 8 by omega)
    with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
  · exact im.d.above
  · exact im.m.above
  · exact im.ma.above
  · exact im.ip.above
  · exact im.ex.above
  · exact im.l.above
  · exact im.r.above
  · exact im.g.above
  · have ex : b.extra = true := by cases y : b.extra <;> simp [Bundle.size,y] at lt ⊢
    exact (im.res ex).above

theorem emitted {e f : Bytes} (same : traceOf v = traceOf s) (a : Emits v t e) (d : Emits t z f) :
    traceOf z = traceOf (OwnerTriple.logged s [e,f]) := by
  rw [d.trace]
  have first := a.trace
  simp only [traceOf,OwnerTriple.logged,Prod.mk.injEq] at same first ⊢
  rcases same with ⟨s1,s2,s3,s4,s5,s6,s7,s8⟩
  rcases first with ⟨f1,f2,f3,f4,f5,f6,f7,f8⟩
  simp [f1,f2,f3,f4,f5,f6,f7,f8,s1,s2,s3,s4,s5,s6,s7,s8]

theorem observed (pre : Frame s u (ReceiptMaterialPrepare.total b)) (im : Data u q msg b)
    (h : Effect u z q b) : Written s z q b := by
  obtain ⟨v,t,rows,e1,e2,le⟩ := h.steps
  have low := pre.level
  have high := rows.frame.stack
  refine ⟨?_,?_,emitted (rows.trace.trans pre.trace) e1 e2,u,pre,h⟩
  · intro i mem
    have lo := original im i (rows.bound i mem)
    exact FundEvent.move (rows.get i mem).1 (fun j l _ =>
      (e2.keep j (by omega)).trans (e1.keep j (by omega)))
  · intro j lo untouched
    exact (e2.keep j (by omega)).trans ((e1.keep j (by omega)).trans
      ((rows.frame.keep j (by omega) untouched).trans (pre.keep j lo)))

end Program.ReceiptMaterialEffect
