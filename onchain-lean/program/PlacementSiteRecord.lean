import PlacementSite

namespace Program.PlacementSiteRecord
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

def Current (rec : Raw) (loc : Venue.Tick.Location) :=
  byte rec 82 = loc.side ∧ (word rec 83).toBitVec.toInt = loc.page ∧
    byte rec 91 = UInt8.ofNat loc.offset ∧ word rec 92 = 1 ∧ 0 < word rec 100

variable (d : Data s ctx a r l ip rec layout)
    (active : kind ip = 1) (good : Admitted ip rec layout)
    (built : Built s t ctx a l ip)
include d active good built

theorem record :
    (matchesRecord t r (site ip layout) ↔ Current rec (site ip layout)) ∧
    (t.readU64 (r+100)).toNat = Wire.read rec.data 100 8 := by
  obtain ⟨frame,range,_⟩ := PlacementSite.live d active good built
  have hi := d.limit
  have high := d.high
  have low := d.src.low
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have im : BytesAt t r rec.data := FundEvent.move d.record
    (fun j ge _ => frame.keep j (by omega) (.inr (by omega)))
  have sz := d.recSize
  have side : t.readU8 (r+82) = byte rec 82 := AccountImage.asByte im 82 (by omega)
  have page : t.readU64 (r+83) = word rec 83 := OwnerRead.wordAt im 83 (by omega)
  have off : t.readU8 (r+91) = byte rec 91 := AccountImage.asByte im 91 (by omega)
  have bit : t.readU64 (r+92) = word rec 92 := OwnerRead.wordAt im 92 (by omega)
  have gen : t.readU64 (r+100) = word rec 100 := OwnerRead.wordAt im 100 (by omega)
  exact ⟨by rw [matchesRecord,Current,side,page,off,bit,gen,TickHeader.signed _ _ range],
    read64 im 100 (by omega)⟩

theorem indexedCase :
    indexed ctx r t = .ok () u ↔
      Current rec (site ip layout) ∧ loaded ctx r (ctx+240) t = .ok () u := by
  have bytes := (PlacementSite.live d active good built).2.2.1
  have gate := TickPriorPage.guard bytes r
  rw [← (record d active good built).1,TickPriorPage.splitOp]
  by_cases hit : matchesRecord t r (site ip layout)
  · rw [bind (gate.1 hit),and_iff_right hit]
  · rw [refused (gate.2 hit)]
    simp only [hit,false_and]
    exact iff_of_false (by intro op;contradiction) id

end Program.PlacementSiteRecord
