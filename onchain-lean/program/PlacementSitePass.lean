import PlacementSiteRead

namespace Program.PlacementSitePass
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankTail (Tail rest)
open PlacementBankInput (rows slots)
open PlacementBankStep (Ready)
open AccountView (dataPtr)
open TickOldCell (saved)
open CollectTable (input)
open CollectView (View)
open CollectSequence (bind refused)
open Governance (field)
variable {s t u v w z : SvmState} {p len height ctx r a l acc : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {rec layout raw ip : Raw} {k : Key} {prior : List Key} {n : Nat}
    {loc : Venue.Tick.Location}

open PlacementPageSlot (Slot)
open TickPriorPage (loaded)
open TickInspect (signLot)

open PlacementMemberDecision (kind Valid Built)
open TickMemberRead (orders)
open TickMemberWeight (member)
open Venue.Release (leg)
open TickLocationImage (locationBytes)
open PlacementMemberSource (Source)

open PlacementSite (Data origin site shard Admitted)
open TickAddress (search buffer)
open TickPriorPage (matchesRecord)
open PlacementPageDecision (Eligible)
open TickBefore (indexed)

open PlacementSiteRuntime (Service Bank savedFrame)
open PlacementSiteRecord (Current)

open PlacementSiteRead (Receipt Present)
open LaneCashPriorImage (make)
open PlacementTickWindow (Below)

def Rule (e : Governance.Env) (ip rec layout : Raw) (extra : List Raw) :=
  Admitted ip rec layout ∧
    (kind ip = 1 → Current rec (site ip layout) ∧ Present e ip rec layout extra)

def Calls (w : SvmState) (ctx a r l : Ptr) (e : Governance.Env) (ip rec layout : Raw) :=
  kind ip = 1 → Admitted ip rec layout → Current rec (site ip layout) →
    ∀ t, make ctx a l w w = .ok () t → Service t ctx r e ip rec layout

def Outcome (s w u : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (ctx : Ptr)
    (e : Governance.Env) (ip rec layout : Raw) (prior : List Key) :=
  Below w u ctx ∧
    if kind ip = 1 then Receipt s u p xs ctx e ip rec layout prior
    else View u ctx (rest s p xs) prior

variable (bank : Bank s w p len xs ctx a r l e ip rec layout prior)
    (tail : Tail xs keys) (svc : Calls w ctx a r l e ip rec layout)
include bank tail svc

theorem accepted (ok : Tick.before ctx r a l w = .ok () u) :
    Rule e ip rec layout (rest s p xs) ∧ Outcome s w u p xs ctx e ip rec layout prior := by
  have hi := bank.data.limit
  have high := bank.data.high
  have endAt : r.toNat+124 ≤ 2^64 := by
    have cap := bank.data.record.fits
    rw [bank.data.recSize] at cap;exact cap
  obtain ⟨valid,t,op,built,step⟩ :=
    (PlacementMemberDecision.decision bank.data.src (by omega) endAt).mp ok
  have good := (PlacementSite.terms bank.data).mp valid
  have post := (PlacementBefore.success bank.data.src (by omega) endAt bank.view hi bank.room ok).2
  obtain ⟨_,_,_,keep,other⟩ := post
  refine ⟨⟨good,?_⟩,keep,?_⟩
  · intro active
    rw [ite_eq_left active] at step
    obtain ⟨current,hit⟩ := (PlacementSiteRecord.indexedCase bank.data active good built).mp step
    exact ⟨current,(PlacementSiteRead.decision bank active good built
      (svc active good current t op) tail).mp ⟨u,hit⟩⟩
  · by_cases active : kind ip = 1
    · rw [ite_eq_left active] at step ⊢
      obtain ⟨current,hit⟩ := (PlacementSiteRecord.indexedCase bank.data active good built).mp step
      exact PlacementSiteRead.selected bank active good built (svc active good current t op) tail hit
    · rw [ite_eq_right active] at other ⊢
      exact other.2

theorem decision :
    (∃ u, Tick.before ctx r a l w = .ok () u) ↔ Rule e ip rec layout (rest s p xs) := by
  constructor
  · rintro ⟨u,op⟩
    exact (accepted bank tail svc op).1
  · rintro ⟨good,live⟩
    have hi := bank.data.limit
    have high := bank.data.high
    have endAt : r.toNat+124 ≤ 2^64 := by
      have cap := bank.data.record.fits
      rw [bank.data.recSize] at cap;exact cap
    have valid := (PlacementSite.terms bank.data).mpr good
    have gate := PlacementMemberWidth.decision (cash:=w.readU64 (a+45)) (scale:=w.readU64 (l+46))
      bank.data.src
    obtain ⟨t,run⟩ := gate.1.mpr valid.1
    have built : Built w t ctx a l ip := gate.2 t run
    by_cases active : kind ip = 1
    · obtain ⟨current,present⟩ := live active
      obtain ⟨u,load⟩ := (PlacementSiteRead.decision bank active good built
        (svc active good current t run) tail).mpr present
      refine ⟨u,(PlacementMemberDecision.decision bank.data.src (by omega) endAt).mpr
        ⟨valid,t,run,built,?_⟩⟩
      rw [ite_eq_left active]
      exact (PlacementSiteRecord.indexedCase bank.data active good built).mpr ⟨current,load⟩
    · refine ⟨t,(PlacementMemberDecision.decision bank.data.src (by omega) endAt).mpr
        ⟨valid,t,run,built,?_⟩⟩
      rw [ite_eq_right active]

end Program.PlacementSitePass
