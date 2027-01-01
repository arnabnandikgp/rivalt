import PlacementDepartureCarry
import PlacementVisits

namespace Program.PlacementDepartureCoverage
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

def legacy (e : Governance.Env) (ma : Raw) (msg : Bytes) :=
  if rev msg = 0 then ((e.derive (seeds ma (ident msg))).map Prod.fst).toList else []

def required (e : Governance.Env) (msg : Bytes) (ma ip rec layout : Raw) :=
  let base := key rec 10 :: legacy e ma msg
  if kind ip = 1 then
    (Venue.Tick.pageKey e layout (shard rec) (site ip layout)).toList ++ base
  else base

def full (v : SvmState) (ctx : Ptr) :=
  PlacementExtras.complete (v.readU64 (ctx+24)) (v.readU64 (ctx+32))

theorem tracked (allow : Allowed e ma msg extra mask) :
    Tracked mask extra (legacy e ma msg) := by
  unfold Allowed at allow
  unfold legacy
  split at allow
  · next new =>
    obtain ⟨k,b,answer,_,_,tr⟩ := allow
    rw [ite_eq_left new,answer]
    exact tr
  · next old =>
    subst mask
    rw [ite_eq_right old]
    exact CollectTracked.empty _

theorem equiv (allow : Allowed e ma msg extra mask) (tr : Tracked mask extra prior)
    (known : PlacementContextView.Known extra prior) (k : Key) :
    k ∈ prior ↔ k ∈ legacy e ma msg := by
  have both (x : Raw) (present : x ∈ extra) :
      x.account.key ∈ prior ↔ x.account.key ∈ legacy e ma msg := by
    obtain ⟨j,atIndex⟩ := List.mem_iff_getElem?.mp present
    have same := (tr j).symm.trans (tracked allow j)
    simpa only [atIndex,Option.some.injEq,exists_eq_left'] using same
  constructor
  · intro mem
    obtain ⟨x,here,rfl⟩ := known k mem
    exact (both x here).mp mem
  · intro mem
    have existsKey : ∃ x ∈ extra, x.account.key = k := by
      unfold Allowed at allow
      unfold legacy at mem
      split at allow
      · next new =>
        obtain ⟨j,b,derived,_,⟨x,hit,_⟩,_⟩ := allow
        rw [ite_eq_left new,derived] at mem
        have eq : k = j := List.mem_singleton.mp mem
        subst j
        exact ⟨x,RiskWire.lookup_bound hit⟩
      · next old => rw [ite_eq_right old] at mem;contradiction
    obtain ⟨x,here,rfl⟩ := existsKey
    exact (both x here).mpr mem

theorem exactSet {used : List Key} (f : Carry v z ctx a) (view : View v ctx extra prior)
    (same : ∀ k, k ∈ prior ↔ k ∈ used) :
    full z ctx = true ↔ Cross.accountSet extra used = true := by
  have len : z.readU64 (ctx+24) = v.readU64 (ctx+24) := PlacementDepartureCarry.wordAt f 24 (by decide)
  have bits : z.readU64 (ctx+32) = v.readU64 (ctx+32) := PlacementDepartureCarry.wordAt f 32 (by decide)
  rw [full,len,bits,PlacementVisits.complete view.size view.cap view.tracked,Cross.exactSet,
    and_iff_right view.distinct]
  constructor
  · intro cover k
    refine ⟨fun mem => view.known k ((same k).mpr mem),?_⟩
    rintro ⟨x,mem,rfl⟩
    exact (same _).mp (cover x mem)
  · intro cover x mem
    exact (same _).mpr ((cover _).mpr ⟨x,mem,rfl⟩)

theorem complete (f : Carry v z ctx a) (allow : Allowed e ma msg (rest s p xs) mask)
    (tr : Tracked mask (rest s p xs) prior) (known : PlacementContextView.Known (rest s p xs) prior)
    (post : Outcome s w v p xs ctx e ip rec layout (key rec 10 :: prior)) :
    full z ctx = true ↔
      Cross.accountSet (rest s p xs) (required e msg ma ip rec layout) = true := by
  have same := equiv allow tr known
  obtain ⟨_,view⟩ := post
  unfold required
  by_cases active : kind ip = 1
  · rw [ite_eq_left active] at view ⊢
    obtain ⟨k,_,_,answer,_,_,_,_,_,endView⟩ := view
    rw [answer]
    apply exactSet f endView
    intro j
    change j ∈ k :: key rec 10 :: prior ↔ j ∈ k :: key rec 10 :: legacy e ma msg
    simp only [List.mem_cons,same]
  · rw [ite_eq_right active] at view ⊢
    apply exactSet f view
    intro j
    simp only [List.mem_cons,same]

end Program.PlacementDepartureCoverage
