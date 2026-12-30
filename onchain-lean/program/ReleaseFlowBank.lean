import ReleaseFlowTail

namespace Program.ReleaseFlowBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseSlot ReleaseRoute ReleaseBranch TickPath
variable {s t u v y : SvmState} {ctx n left right seq rev : Ptr} {o m p l pool ledger : Raw} {x : Row}
    {b : Slots} {z : Plan} {mode : Mode} {keys : RiskWire.Keys} {out : Cross.Stage}
    {change : Venue.Tick.Change} {a dest : Site} {cap : Ptr}

open ReleaseFlow ReleaseReorder ReleaseFlowTail CollectShardHost

theorem lookup (st : Cross.Stage) (domain account k : Key) (keys : RiskWire.Keys)
    (x : Row) (pool : Raw) (seq : Ptr) :
    RiskWire.lookup (stage domain account st keys x (ReleasePayment.credit x) pool seq).remaining k =
      (RiskWire.lookup st.remaining k).map (fun r =>
        if r.account.key == keys.settlement then {r with data := updated pool (ReleasePayment.credit x) seq}
        else r) := by
  simp only [stage,RiskWire.lookup,List.find?_map]
  congr 2
  funext r
  simp only [Function.comp]
  split <;> rfl

theorem unchanged {st : Cross.Stage} (row : RowPost s t b ctx z p l keys x st out)
    (k : Key) (ne : k ≠ keys.settlement) : RiskWire.lookup out.remaining k = RiskWire.lookup st.remaining k := by
  rcases row.effects with ⟨_,rfl,_⟩ | ⟨_,pool,seq,_,_,_,_,_,rfl,_⟩
  · rfl
  · rw [lookup]
    cases hit : RiskWire.lookup st.remaining k with
    | none => rfl
    | some a => simp [(RiskWire.lookup_bound hit).2,ne]

variable (h : Input s b ctx z mode o m p l keys x)
    (r : ReleaseFlowTail.Post s u b ctx n left right z mode o m p l keys x change out seq rev ledger)

include h in
theorem outside {q j : Ptr} (away : clear q mode) (ge : q.toNat ≤ j.toNat)
    (lt : j.toNat < q.toNat+88) : mode.outside j := by
  cases mode with
  | inactive => trivial
  | indexed a dest cap =>
    obtain ⟨_,_,_,_,_,src⟩ := h.members
    obtain ⟨x,y⟩ := away
    have pair := src.migrate.program.pair
    exact ⟨TickHandoff.outsidePage (TickCounter.layout pair.old.data pair.old.size pair.old.off)
      (by unfold inSpanNat;omega),TickHandoff.outsidePage
      (TickCounter.layout pair.dest.data pair.dest.size pair.dest.off) (by unfold inSpanNat;omega)⟩

include h r in
theorem unrelated (k : Key) (ne : k ≠ keys.settlement) (other : k ∉ names mode) :
    RiskWire.lookup out.remaining k = RiskWire.lookup z.xs k := by
  obtain ⟨t,row,last⟩ := r.progress
  rw [unchanged row k ne]
  change RiskWire.lookup change.pages k = _
  cases mode with
  | inactive => rw [last.pages.1]
  | indexed a dest cap =>
    obtain ⟨_,_,_,_,_,src⟩ := h.members
    obtain ⟨c,d,_,_,same,_⟩ := last.pages
    by_cases eq : a.loc = dest.loc
    · have key := src.migrate.program.pair.pages.same
        (src.migrate.program.pair.pages.staying.mp eq).1
      simp [names,eq] at other
      exact same k other (by rw [← key];exact other)
    · simp [names,eq] at other
      exact same k other.1 other.2

end Program.ReleaseFlowBank
