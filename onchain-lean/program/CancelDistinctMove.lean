import CancelDistinctVisit

namespace Program.CancelDistinctMove
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelAliasWindow (Window)
open CancelAliasMask (Original)
variable {s t u v bank : SvmState} {ctx p len a : Ptr}
variable {xs : List SerializedAccSpec} {m : Nat} {ip : Raw}
variable {r : Ptr}
open CancelDistinctWindow (Passive localStep)
open PlacementMemberDecision (kind)
variable {l : Ptr} {rec layout : Raw}
open CancelPriorStart (finish)
variable {height : Ptr}
open PlacementMemberSource (Source)
open CancelRenewVisits (mask)
open CancelMovementPlan (lookup)
open CancelDistinctFinish (idle live)
open CancelDistinctRecord (Fixed record)

theorem original (f : Fixed bank p xs r rec) (win : Window bank s p xs len ctx m)
    (hi : ctx.toNat+424 ≤ bank.stackSp.toNat) (pass : Passive xs)
    (space : 632 ≤ s.stackSp.toNat)
    (src : Source s ctx a ip) (scale : s.readU64 (l+46) = word layout 46)
    (op : CancelArrival.run ctx r a l s = .ok () t)
    (done : mask t ctx = true) : CancelIsolatedIndex.Original xs := by
  rw [CancelArrival.run,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨u,plan,finish⟩ := op
  obtain ⟨v,_,prep,search,_⟩ := (CancelMovementPlan.result src scale).mp plan
  have height : bank.stackSp.toNat ≤ 0x400000000 := win.view.bank.low
  have top : ctx.toNat+424 ≤ 0x400000000 := by omega
  have fr := PlacementBefore.frame prep.built top
  have later := localStep win hi fr
  have level := fr.level
  by_cases active : kind ip = 1
  · rw [lookup,ite_eq_left active] at search
    rw [PlacementBefore.cost,ite_eq_left active] at level
    exact CancelDistinctVisit.visit f later hi pass (by omega) (prep.live active).2 search finish done
  · rw [lookup,ite_eq_right active,pure_ok_iff] at search
    obtain ⟨_,rfl⟩ := search
    rw [PlacementBefore.cost,ite_eq_right active] at level
    exact idle later top f.high done (record f later top) (by rw [prep.index];exact active)
      (prep.idle active) (by omega) finish

end Program.CancelDistinctMove
