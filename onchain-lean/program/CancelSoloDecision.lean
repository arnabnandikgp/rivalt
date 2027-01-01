import CancelSoloHealth

namespace Program.CancelSoloDecision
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

def probe (ctx p buf amount total : Ptr) : SolanaM Unit := do
  let risk ← Collect.snapshot ctx (p+53)
  test buf p risk amount total

structure Start (r : Request) (s : SvmState) (ctx p buf : Ptr) (used : List Key) : Prop where
  site : Site r s ctx p used
  good : Portfolio.validLeg (Venue.Release.leg r.position) = true
  level : s.stackSp = buf
  cap : buf.toNat+96 ≤ ctx.toNat
  room : 240 ≤ buf.toNat
  balance : Balance s buf (cash r).toNat []

variable (h : Start r s ctx p buf used)
include h

theorem preserved (eff : Effect s t ctx 192) :
    Balance t buf (cash r).toNat [] := by
  have lev := h.level
  have cap := h.cap
  have ht := h.site.view.hi
  have sp : Space buf := by unfold Space;omega
  have first := sp.pos 0 (by decide)
  have next := sp.pos 3 (by decide)
  have level := congrArg UInt64.toNat lev
  refine ⟨?_,?_⟩
  · exact (WideMemory.unchanged (s:=s) (t:=t) (sp.fit 0)
      (fun j ge lt => eff.keep j (by omega) (.inl (by omega)))).trans h.balance.weighted
  · exact (WideMemory.unchanged (s:=s) (t:=t) (sp.fit 3)
      (fun j ge lt => eff.keep j (by omega) (.inl (by omega)))).trans h.balance.net

theorem evaluated (q : Quote r st price)
    (loc : Located s t ctx (p+53) f r.keys r.extra used st price) :
    (∃ w, test buf p (dataPtr f.risk) (cash r) (reserved r) t = .ok () w) ↔ Trigger r price := by
  have eff := loc.effect
  have depth := eff.level
  have lev := h.level
  have cap := h.cap
  rw [lev] at depth
  have room := h.room
  have ht := h.site.view.hi
  have stay := eff.above h.site.view.lo ht
  have data := FundEvent.move h.site.position (t:=t) (fun j ge _ =>
    stay _ (Nat.le_trans h.site.above ge))
  have d := CancelSoloHealth.fields data h.site.size h.site.above q
    (CollectTable.image loc.risk (by omega)).bytes
    loc.risk.above (show buf.toNat+96 ≤ 0x400000000 by omega)
  exact CancelSoloHealth.eligible d (by omega) (by omega) (by unfold Space;omega)
    (preserved h eff) (CancelSoloHealth.valid q h.good)

theorem decision :
    (∃ w, probe ctx p buf (cash r) (reserved r) s = .ok () w) ↔ Eligible r := by
  constructor
  · rintro ⟨w,ok⟩
    rw [probe,bind_ok_iff] at ok
    obtain ⟨a,t,read,check⟩ := ok
    obtain ⟨st,price,f,quote,loc,rfl⟩ := CancelSoloLookup.committed h.site read
    exact ⟨st,price,quote,(evaluated h quote loc).mp ⟨w,check⟩⟩
  · rintro ⟨st,price,q,trigger⟩
    obtain ⟨t,f,loc,read⟩ := CancelSoloLookup.complete h.site q
    obtain ⟨w,op⟩ := (evaluated h q loc).mpr trigger
    exact ⟨w,(bind_ok_iff ..).mpr ⟨_,t,read,op⟩⟩

end Program.CancelSoloDecision
