import CancelSoloInput

namespace Program.CancelSoloTrack
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountView (keyPtr dataPtr)
open CollectSequence (bind refused Addresses)
open CollectView (View Effect)
open CollectSelected (Found locate inspect)
open CollectRiskFind (Located)
open CollectTable (input)
open Portfolio (Row)
variable {s t u v w z : SvmState} {ctx a p risk buf : Ptr} {f : Found} {used : List Key}
    {price st : Raw}
open CancelSoloRule (Request Quote Site Eligible Trigger cash reserved mid row)
variable {r : Request}
open PlacementPreview (sound)
open PlacementArea (Space)
open CancelKeeperBalance (Balance)
open CancelHealth (exposed breach)
variable {x : Row} {amount total : Ptr}
open CancelSoloHealth (test)
open CancelKeeperWalk (isolated)
open CancelSoloDecision (probe Start)
open CancelSoloLaunch (Ready Service base)

def marked (r : Request) (used : List Key) := r.keys.risk :: r.keys.state :: used

theorem visits (h : Start r s ctx p buf used)
    (ok : probe ctx p buf (cash r) (reserved r) s = .ok () w) :
    View w ctx r.extra (marked r used) := by
  rw [probe,bind_ok_iff] at ok
  obtain ⟨a,t,snap,last⟩ := ok
  obtain ⟨st,price,f,q,loc,rfl⟩ := CancelSoloLookup.committed h.site snap
  have high := h.site.above
  have top := h.site.view.hi
  have cap := h.cap
  have room := h.room
  have depth := loc.effect.level
  rw [h.level] at depth
  have span := h.site.position.fits
  rw [h.site.size] at span
  have addr : (p+53).toNat = p.toNat+53 := u64_add_ofNat_toNat_noWrap (k:=53) (by omega)
  have area : Space buf := by unfold Space;omega
  rw [test,bind_ok_iff] at last
  obtain ⟨seen,v,add,assess⟩ := last
  obtain ⟨k,u,_,checked,total⟩ := CancelAliasWrites.add area
    ⟨by omega,by omega,by omega⟩ add
  have finish := total.thenDo (CancelAliasWalk.finish area assess)
  apply CollectArrange.view (CollectView.advance loc.view checked) finish.level
  intro j ge
  exact finish.keep j (.inr (by omega))

theorem receipt (h : Ready r s ctx p used) (svc : Service r s ctx p)
    (ok : isolated ctx p (reserved r) s = .ok () w) :
    Eligible r ∧ View w ctx r.extra (marked r used) ∧
    ∃ k, k ≤ 48 ∧ Effect s w ctx (288+k) := by
  obtain ⟨k,limit,fr,_⟩ := CancelFinishFrame.kept h.view h.room h.position h.size h.above ok
  obtain ⟨t,init,op⟩ := CancelSoloLaunch.start h svc
  rw [op] at ok
  exact ⟨(CancelSoloDecision.decision init).mp ⟨w,ok⟩,visits init ok,k,limit,fr⟩

end Program.CancelSoloTrack
