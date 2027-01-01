import LaneCashLookup
import LaneEndCashFind

namespace Program.LaneCashVisit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput CollectTable CollectView
open AccountView (dataPtr keyPtr)
open Governance (Env)
variable {s t u : SvmState} {ctx q acc pid domain : Ptr} {xs : List Raw} {used : List Key}
  {k dom : Key} {x : Raw} {e : Env}

open CollectSearch CollectMask
open CollectLookup (mark bit bindStep)
open LaneCashLookup (select selected)

theorem found (v : View t ctx xs used)
    (key : AccountImage.KeyAt t q k) (sel : RiskWire.lookup xs k = some x) :
    ∃ addr u, select ctx q t = .ok addr u ∧
      Image (input u) addr x ∧ View u ctx xs (k :: used) ∧ Effect t u ctx 0 := by
  obtain ⟨left,hit,le,post⟩ := search xs key (entries v.tab) v.size
  rw [sel] at post
  obtain ⟨nz,item,addr,entry,skip⟩ := post
  let n := t.readU64 (ctx+24)
  let i := n-left
  let u := mark t ctx i
  have size := v.size
  have cap := v.cap
  have index : i.toNat < 64 := by
    unfold i n
    rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr le)]
    omega
  have change : Effect t u ctx 0 := CollectView.marked v i
  have stable := change.above v.lo v.hi
  have atAddr : Image (input t) addr x := by
    obtain ⟨a,run,image⟩ := CollectTable.read v.tab item
    rw [skip t (fun _ _ => rfl)] at run
    cases run
    exact image
  refine ⟨addr,u,?_,moved stable atAddr,?_,change⟩
  · have z : left ≠ 0 := by intro eq;rw [eq,UInt64.toNat_zero] at nz;omega
    rw [selected hit rfl rfl le,ite_eq_right z]
    have check : inputAddr addr 164 u = .ok addr u :=
      inputAddr_ok (room := 164) entry.low (by have := entry.high;change addr.toNat+164 < 2^64;omega) _
    exact (bindStep (skip u stable) (fun acc => inputAddr acc 164)).trans check
  · have ref := RiskWire.lookup_bound sel
    apply transport v change
    · rw [← ref.2]
      exact CollectTracked.add v.distinct v.tracked item (bit t ctx i index)
    · intro a ha
      rcases List.mem_cons.mp ha with rfl | prior
      · exact ⟨x,ref⟩
      · exact v.known a prior


theorem missing (v : View t ctx xs used) (key : AccountImage.KeyAt t q k)
    (sel : RiskWire.lookup xs k = none) : select ctx q t = .err 6013 t := by
  obtain ⟨left,hit,le,post⟩ := search xs key (entries v.tab) v.size
  rw [sel] at post
  exact (selected hit rfl rfl le).trans (ite_eq_left (show left = 0 from post))

end Program.LaneCashVisit
