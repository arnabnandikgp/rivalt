import PlacementDepartureLevel

namespace Program.PlacementDepartureRemoval
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankTail (Tail rest)
open PlacementBankInput (rows slots)
open PlacementBankStep (Ready)
open AccountView (dataPtr)
open CollectTable (input)
open CollectView (View)
open CollectSequence (bind refused)
open BankReleaseMark (Mark)
open PlacementMemberDecision (kind Built)
open PlacementSite (Data origin site Admitted)
open PlacementSiteRuntime (Bank)
open TickPriorPage (loaded)
open TickOldCell (saved)
open Venue.Release (leg)
variable {s t u v w z : SvmState} {p len ctx r a l acc : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {rec layout raw ip : Raw} {k : Key} {prior : List Key} {n : Nat}
    {loc : Venue.Tick.Location} {x : Venue.Tick.Member}

open PlacementSite (shard)
open PlacementPageSlot (Slot)
open TickCell (entry occupied)
open PlacementSiteRead (Receipt)
open PlacementSitePass (Rule Outcome)
open PlacementDepartureStamp (Stamp)

open PlacementDeparturePage (Match)
open PlacementChosen (Chosen cursor)
open PlacementTickPass (position)
variable {height i mask : Ptr}

open PlacementDepartureSpan (Span)
open PlacementPostingPrice (Amounts)
open PlacementRequestTerms (Valid)
open PlacementPostingSlot (number)
variable {retained total cost : Ptr} {msg : Bytes} {m : Nat}

open PlacementPackedTrailer (seeds rev ident)
open PlacementPackedCheck (Allowed)
open PlacementDepartureCarry (Carry)
open CollectMask (Tracked)
variable {ma : Raw} {extra : List Raw}

open PlacementDepartureCoverage (full required)
open PlacementDepartureSpan (span selected apart)
open TickPath (Site)
variable {d : Venue.Tick.Cell} {next : Ptr}

open PlacementDepartureInput (Input record point location)

def Removal (e : Governance.Env) (extra : List Raw) (ip rec layout raw : Raw) (d : Venue.Tick.Cell) :=
  ∃ old, Venue.Tick.find e layout (shard rec) (site ip layout) extra = some (raw,old) ∧
    Venue.Tick.remove old (origin ip) (Wire.read rec.data 100 8) = some d ∧
    Venue.Tick.backed d = true

def AllowedMove (e : Governance.Env) (extra : List Raw) (ip rec layout : Raw) :=
  kind ip = 1 → ∃ raw d, Removal e extra ip rec layout raw d

variable (bank : Input s z p len xs ctx e ip rec layout)
    (good : Admitted ip rec layout) (active : kind ip = 1)
    (matchAt : Match s p xs e ip rec layout raw acc)
include good active matchAt

theorem found :
    Venue.Tick.find e layout (shard rec) (site ip layout) (rest s p xs) =
      some (raw,entry raw (site ip layout).offset) := by
  have off : (site ip layout).offset < 64 := (Venue.Tick.splitTick ..).1
  have page : Venue.Tick.page e layout (shard rec) (site ip layout) raw =
      some (entry raw (site ip layout).offset) :=
    (TickCell.host (PlacementDeparturePage.range active good) off _).mpr
      ⟨matchAt.header,matchAt.occupied,rfl⟩
  simp [Venue.Tick.find,matchAt.key,matchAt.lookup,page]

include bank

theorem allowed :
    DepartureRoute.allowed z ctx (point ip layout raw acc) d ↔
      Removal e (rest s p xs) ip rec layout raw d := by
  have gen := (bank.stamp.live active).2
  simp only [DepartureRoute.allowed,TickDeparture.accepts,point,gen,
    and_iff_right matchAt.occupied,and_iff_right matchAt.valid,Removal,found good active matchAt,
    Option.some.injEq,Prod.mk.injEq,true_and,exists_eq_left']

omit good active matchAt in
theorem idle (away : kind ip ≠ 1) (next : Ptr) :
    ∃ u, PlacementDeparture.movement ctx (record p len xs) next z = .ok () u ∧
      u.stackSp.toNat+112 = z.stackSp.toNat ∧
      GovernEmit.Emits z u (PlaceMovement.event rec.data next.toNat) := by
  have low := bank.low
  have hi := bank.limit
  have high := bank.high
  have space := bank.space
  have no : z.readU8 (ctx+240) ≠ 1 := by rw [bank.stamp.kindAt];exact away
  obtain ⟨u,op,post⟩ := PlaceMovement.emit ⟨bank.data,by omega⟩ (Nat.le_of_eq bank.size.symm)
    (by omega) next
  rw [DepartureRoute.absent no]
  refine ⟨u,op,?_,post⟩
  rw [PlacementDepartureLevel.idle op,u64_sub_toNat_noWrap (by change 112 ≤ z.stackSp.toNat;omega),
    show (112:Ptr).toNat = 112 by rfl]
  omega

omit active matchAt in
theorem decision (next : Ptr) :
    (∃ u, PlacementDeparture.movement ctx (record p len xs) next z = .ok () u) ↔
      AllowedMove e (rest s p xs) ip rec layout := by
  by_cases live : kind ip = 1
  · obtain ⟨raw,acc,hit,source⟩ := bank.live live
    rw [DepartureReceipt.decision source]
    constructor
    · rintro ⟨d,ok⟩ _
      exact ⟨raw,d,(allowed bank good live hit).mp ok⟩
    · intro yes
      obtain ⟨other,d,rem⟩ := yes live
      have same : raw = other := by
        obtain ⟨c,eq,_⟩ := rem
        rw [found good live hit] at eq
        exact (Prod.mk.inj (Option.some.inj eq)).1
      subst other
      exact ⟨d,(allowed bank good live hit).mpr rem⟩
  · obtain ⟨u,op,_⟩ := idle bank live next
    exact iff_of_true ⟨u,op⟩ (fun yes => (live yes).elim)

end Program.PlacementDepartureRemoval
