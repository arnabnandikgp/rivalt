import CancelAliasSnapshot
import CancelFinishRelease

namespace Program.CancelFinishSnapshot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlacementIndividualAliasSearch (derive start)
open CollectView (View Effect)
open CollectSelected (Found)
variable {s t u v w z : SvmState} {ctx p len q acc slot buf pid n a : Ptr}
    {extra : List Raw} {used : List Key} {f : Found} {domain : Ptr}

/-- A successful lookup adds a key from the presented account table.
This frame fact uses no hypothesis about which risk keys will match. -/
theorem lookup (h : View s ctx extra used) (room : 40 ≤ s.stackSp.toNat)
    (ok : Collect.lookup ctx buf n s = .ok acc u) :
    Effect s u ctx 40 ∧ ∃ k, View u ctx extra (k :: used) := by
  have op := ok
  rw [CollectLookup.split,bind_ok_iff] at op
  obtain ⟨q,v,step,_⟩ := op
  obtain ⟨fr,k,key⟩ := derive room step
  have pre := CollectView.advance h fr
  cases selected : RiskWire.lookup extra k with
  | none =>
    have hi := pre.hi
    have miss := CollectLookup.lookup step
      (show CollectLookup.Readable v ctx q extra k from
        ⟨key,CollectTable.entries pre.tab,pre.size,pre.cap,by omega⟩)
    rw [selected] at miss
    rw [ok] at miss
    contradiction
  | some x =>
    obtain ⟨addr,t,hit,_,next,marked⟩ := CollectVisit.found pre step key selected
    rw [ok] at hit
    cases hit
    exact ⟨CollectView.chain (CollectView.same fr _) marked,k,next⟩

theorem arranged (h : View s ctx extra used) (fr : Effect s u ctx 152)
    {keys : List Key} (mid : View u ctx extra keys)
    (slot domain : Ptr) (depth : (CollectMarket.buffer s).toNat+112 = s.stackSp.toNat) :
    let y := CollectArrange.args u slot domain (CollectMarket.buffer s)
    Effect s y ctx 152 ∧ View y ctx extra keys := by
  intro y
  have limit := s.stackSp.toNat_lt
  have lo := h.lo
  have keep := CollectArrange.keep u slot domain (b:=CollectMarket.buffer s) (by omega)
  exact ⟨⟨fr.level,fun j ge away => (keep j (by omega)).trans (fr.keep j ge away),fr.trace⟩,
    CollectArrange.view mid rfl (fun j ge => keep j (by omega))⟩

theorem locate (h : View t ctx extra used) (room : 192 ≤ t.stackSp.toNat)
    (ok : CollectSelected.locate ctx slot t = .ok f u) :
    Effect t u ctx 192 ∧ ∃ r k, View u ctx extra (r :: k :: used) := by
  rw [CollectPath.split,CollectPath.run,bind_ok_iff] at ok
  obtain ⟨b,v,beginOp,next⟩ := ok
  obtain ⟨rfl,fr⟩ := start (by omega) beginOp
  have firstLevel := fr.level
  rw [bind_ok_iff] at next
  obtain ⟨state,w,hit,last⟩ := next
  obtain ⟨first,k,mid⟩ := lookup (CollectView.advance h fr) (by omega) hit
  rw [CollectPath.finish,bind_ok_iff,OwnerContext.one] at last
  obtain ⟨y,valid,step⟩ := last
  have ro := LaneCashProbe.state state (t.readU64 ctx) (CollectMarket.buffer t) w
  have same : y = w := by rw [valid] at ro;exact ro
  subst y
  rw [bind (CollectArrange.run ..),bind_ok_iff] at step
  obtain ⟨risk,z,op,done⟩ := step
  rw [pure_ok_iff] at done
  obtain ⟨rfl,rfl⟩ := done
  obtain ⟨saved,marked⟩ := arranged h (CollectView.chain (CollectView.same fr _) first)
    mid slot (t.readU64 (ctx+8)) (CollectMarket.depth (by omega))
  have level := saved.level
  obtain ⟨second,r,out⟩ := lookup marked (by omega) op
  exact ⟨CollectView.chain saved second,r,k,out⟩

theorem snapshot (h : View t ctx extra used) (room : 192 ≤ t.stackSp.toNat)
    (op : Collect.snapshot ctx slot t = .ok a u) :
    Effect t u ctx 192 ∧ ∃ r k, View u ctx extra (r :: k :: used) := by
  obtain ⟨resolved,_⟩ := (CollectConnect.snapshot ..).mp op
  rw [CollectSelected.split,bind_ok_iff] at resolved
  obtain ⟨f,v,found,pass⟩ := resolved
  obtain ⟨rfl,rfl⟩ := PlacementIndividualAliasSnapshot.inspected pass
  exact locate h room found

end Program.CancelFinishSnapshot
