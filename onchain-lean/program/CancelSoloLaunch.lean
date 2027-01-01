import CancelSoloDecision

namespace Program.CancelSoloLaunch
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

def base (s : SvmState) := s.stackSp-96
def allocated (s : SvmState) := {s with stackSp := base s}

structure Ready (r : Request) (s : SvmState) (ctx p : Ptr) (used : List Key) : Prop where
  view : View s ctx r.extra used
  room : 336 ≤ s.stackSp.toNat
  id : Address.Stored (input s) (s.readU64 ctx) r.env.runtime.clearing
  domain : Address.Stored (input s) (keyPtr (s.readU64 (ctx+8))) r.domain.account.key
  time : ObserveTime.Values s (ctx+40) r.env.clock
  position : BytesAt s p r.position.data
  above : 0x400000000 ≤ p.toNat
  size : r.position.data.length = 157
  good : Portfolio.validLeg (Venue.Release.leg r.position) = true

def Service (r : Request) (s : SvmState) (ctx p : Ptr) :=
  ∀ t, CancelKeeperTotals.start (base s) (cash r) (allocated s) = .ok () t →
    Addresses t ctx (p+53) r.keys

variable (h : Ready r s ctx p used) (svc : Service r s ctx p)
include h svc

theorem start :
    ∃ t, Start r t ctx p (base s) used ∧
      isolated ctx p (reserved r) s = probe ctx p (base s) (cash r) (reserved r) t := by
  have low := h.view.lo
  have hi := h.view.hi
  have room := h.room
  have top : (base s).toNat+96 = s.stackSp.toNat := by
    rw [base,u64_sub_toNat_noWrap (by change 96 ≤ _;omega),show (96:Ptr).toNat = 96 by rfl]
    omega
  obtain ⟨t,reset,out,bal⟩ := CancelKeeperBalance.reset (allocated s)
    (show Space (base s) by unfold Space;omega) (cash r)
  have level : t.stackSp = base s := out.level
  have fr : GovernInput.Frame s t 96 :=
    ⟨by rw [level];exact top,fun j ge => out.keep j (.inr (by omega)),out.quiet⟩
  have same : CollectSearch.Stable s t := fun j ge => fr.keep j (by omega)
  have id : t.readU64 ctx = s.readU64 ctx :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => fr.keep j (by omega))
  have domain : (ctx+8).toNat = ctx.toNat+8 := u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
  have d : t.readU64 (ctx+8) = s.readU64 (ctx+8) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => fr.keep j (by omega))
  have pos : (ctx+40).toNat = ctx.toNat+40 := u64_add_ofNat_toNat_noWrap (k:=40) (by omega)
  have site : Site r t ctx p used :=
    ⟨CollectView.advance h.view fr,by rw [level];omega,
      by rw [id];exact CollectProgress.held same h.id,
      by rw [d];exact CollectProgress.held same h.domain,
      h.time.preserved (by omega) (fun j ge _ => fr.keep j (by omega)),
      FundEvent.move h.position (fun j ge _ => same j (Nat.le_trans h.above ge)),
      h.above,h.size,svc t reset⟩
  have rd : loadU64 p 45 s = .ok (cash r) s := by
    have eq : s.readU64 (p+45) = cash r :=
      OwnerRead.wordAt h.position 45 (by rw [h.size];decide)
    rw [← eq];rfl
  have stack : stackAlloc 96 s = .ok (base s) (allocated s) := rfl
  refine ⟨t,⟨site,h.good,level,by omega,by omega,bal⟩,?_⟩
  rw [isolated,bind rd,bind stack,bind reset]
  rfl

theorem decision :
    (∃ t, isolated ctx p (reserved r) s = .ok () t) ↔ Eligible r := by
  obtain ⟨t,init,op⟩ := start h svc
  rw [op]
  exact CancelSoloDecision.decision init

end Program.CancelSoloLaunch
