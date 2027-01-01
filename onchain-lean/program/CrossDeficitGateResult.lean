import CrossDeficitRetain

namespace Program.CrossDeficitGateResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CrossDeficitPlan (Track changed changeable fresh next gate)
open CrossDeficitFilter (commit restrict)
open CrossDeficitStage (State Changed)
open CrossDeficitHold (hold)
open CrossDeficitVisible (write)
open CollectSequence (bind refused)
open CrossDeficitPolicy (change)
open FundChunk (Chunk)
variable {s t u v : SvmState} {ctx session p r len : Ptr} {a : Track} {ls : List Nat}

open CrossDeficitRetain (Before)
open OwnerTriple (logged)

def Posted (s t : SvmState) (ctx session r len : Ptr) (b : Bundle)
    (a : Track) (ls : List Nat) (x : Item) (xs : List Item) :=
  let out := write len.toNat a ls x
  if fresh a x then
    ∃ u v w, Chunk s u (dataPtr r) 243 (changed x.risk.raw) ∧
      State v ctx session len (next a x) out xs ∧ Changed u v ctx session out ∧
      WideMemory.Stored v w (ctx+112) (debt x) ∧ GovernEmit.Emits w t (gate b x) ∧
      t.stackSp.toNat+112 = s.stackSp.toNat
  else t = s

def events (b : Bundle) (a : Track) (x : Item) := if fresh a x then [gate b x] else []

theorem trace (h : Posted s t ctx session r len b a ls x xs) :
    traceOf t = traceOf (logged s (events b a x)) := by
  by_cases add : fresh a x
  · simp only [Posted,ite_eq_left add] at h
    obtain ⟨u,v,w,c,_,delta,stored,posted,_⟩ := h
    rw [events,ite_eq_left add]
    exact posted.trace.trans (OwnerEmit.loggedTrace _
      (stored.quiet.trans (delta.quiet.trans c.write.quiet)))
  · simp only [Posted,ite_eq_right add] at h
    rw [events,ite_eq_right add,OwnerTriple.noneLogged,h]

theorem result (h : CrossDeficitGate.Inputs s ctx session p r len a ls x xs)
    (im : Before s ctx session p b x) (ok : PlacementPreview.sound x.leg = true)
    (valid : CrossDeficitPending.valid x) :
    if CrossDeficitPlan.ready a x then
      ∃ t, hold ctx session p r s = .ok () t ∧ Posted s t ctx session r len b a ls x xs
    else ∃ code t, hold ctx session p r s = .err code t ∧ traceOf t = traceOf s := by
  by_cases due : fresh a x
  · have enter := CrossDeficitGate.test h due
    by_cases can : changeable x
    · rw [ite_eq_left can] at enter
      obtain ⟨u,ch,op⟩ := enter
      have current := CrossDeficitGate.later h ch
      by_cases small : a.markets.length < 16
      · have good : CrossDeficitPlan.ready a x := ⟨valid.1,valid.2,fun _ => ⟨can,small⟩⟩
        obtain ⟨v,candidate,view,delta⟩ := CrossDeficitStage.staged current h.order good due
        have ready := CrossDeficitRetain.retained h im ch view.view.fits delta
        obtain ⟨w,t,done,stored,posted,room⟩ := CrossDeficitNotify.issued ready ok due.1
        rw [ite_eq_left good]
        refine ⟨t,?_,?_⟩
        · rw [op,CrossDeficitStorage.parts,bind candidate,done]
        · simp only [Posted,ite_eq_left due]
          rw [delta.level,ch.level] at room
          exact ⟨u,v,w,ch,view,delta,stored,posted,room⟩
      · have bad : ¬ CrossDeficitPlan.ready a x := fun ok => small (ok.2.2 due).2
        rw [ite_eq_right bad,op]
        exact ⟨6042,u,CrossDeficitStorage.full _ rfl (by rw [current.count];omega),ch.write.quiet⟩
    · have bad : ¬ CrossDeficitPlan.ready a x := fun ok => can (ok.2.2 due).1
      rw [ite_eq_right can] at enter
      rw [ite_eq_right bad]
      obtain ⟨code,fail⟩ := enter
      exact ⟨code,s,fail,rfl⟩
  · have good : CrossDeficitPlan.ready a x := ⟨valid.1,valid.2,fun add => (due add).elim⟩
    rw [ite_eq_left good,CrossDeficitFilter.chosen h.state.view h.owes h.market h.state.table,
      ite_eq_right due]
    exact ⟨s,rfl,by simp only [Posted,ite_eq_right due]⟩

end Program.CrossDeficitGateResult
