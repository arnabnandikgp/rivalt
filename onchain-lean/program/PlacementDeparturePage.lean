import PlacementDepartureStamp
import DepartureReceipt

namespace Program.PlacementDeparturePage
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

structure Match (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (ip rec layout raw : Raw) (acc : Ptr) : Prop where
  slot : Slot s p xs raw acc
  key : Venue.Tick.pageKey e layout (shard rec) (site ip layout) = some raw.account.key
  lookup : RiskWire.lookup (rest s p xs) raw.account.key = some raw
  header : TickHeader.accepts e raw layout (shard rec) (site ip layout)
  width : raw.data.length = 4393
  occupied : TickCell.occupied raw (site ip layout).offset
  valid : TickInspect.valid (entry raw (site ip layout).offset) (origin ip).q
  generation : (entry raw (site ip layout).offset).generation = Wire.read rec.data 100 8
  nonempty : 0 < (entry raw (site ip layout).offset).count

theorem range (active : kind ip = 1) (good : Admitted ip rec layout) :
    TickLocate.valid (site ip layout) := by
  obtain ⟨off,nz⟩ := (TickMemberTag.indexed ..).mp active
  rcases good.1.2.2 with pending | flat | fits
  · rw [off] at pending;contradiction
  · exact (nz flat).elim
  · exact fits

theorem matched (active : kind ip = 1) (good : Admitted ip rec layout)
    (read : Receipt s v p xs ctx e ip rec layout prior) :
    ∃ raw acc, Match s p xs e ip rec layout raw acc ∧
      v.readU64 (ctx+416) = dataPtr acc ∧ Image (input v) acc raw ∧
      View v ctx (rest s p xs) (raw.account.key :: prior) := by
  obtain ⟨k,raw,acc,addr,hit,slot,⟨c,find,ok,gen,busy⟩,ptr,im,view⟩ := read
  have key := (RiskWire.lookup_bound hit).2
  unfold Venue.Tick.find at find
  rw [show Wire.read rec.data 79 2 = shard rec by rfl,addr] at find
  simp only [Option.bind_eq_bind,Option.bind_some,hit,Option.pure_def] at find
  obtain ⟨cell,page,eq⟩ := Option.bind_eq_some_iff.mp find
  have same : cell = c := (Prod.mk.inj (Option.some.inj eq)).2
  subst cell
  have off : (site ip layout).offset < 64 := (Venue.Tick.splitTick ..).1
  obtain ⟨header,occupied,rfl⟩ := (TickCell.host (range active good) off c).mp page
  have record := header.1
  simp only [Governance.record,RiskWire.schema,Bool.and_eq_true,beq_iff_eq] at record
  exact ⟨raw,acc,⟨slot,by rw [key];exact addr,by rw [key];exact hit,header,record.1.1.1.2,
    occupied,ok,gen,busy⟩,ptr,im,by rw [key];exact view⟩

end Program.PlacementDeparturePage
