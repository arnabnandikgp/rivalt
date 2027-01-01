import PlacementDepartureSpan

namespace Program.PlacementDepartureCarry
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

/-- The interval updated before movement is exactly the reservation and
count. Keep the frame relative to the state just after tick lookup. -/
structure Carry (v z : SvmState) (ctx a : Ptr) : Prop where
  lo : v.stackSp.toNat ≤ ctx.toNat
  hi : ctx.toNat+424 ≤ 0x400000000
  above : 0x400000000 ≤ a.toNat
  stack : z.stackSp.toNat ≤ v.stackSp.toNat
  quiet : traceOf z = traceOf v
  keep : ∀ j : Ptr, v.stackSp.toNat ≤ j.toNat →
    (j.toNat < a.toNat+137 ∨ a.toNat+149 ≤ j.toNat) → z.mem j = v.mem j

variable (f : Carry v z ctx a)
include f

theorem same (j : Ptr) (lo : ctx.toNat ≤ j.toNat) (hi : j.toNat < ctx.toNat+424) :
    z.mem j = v.mem j := by
  have := f.lo
  have := f.hi
  have := f.above
  exact f.keep j (by omega) (.inl (by omega))

theorem wordAt (j : Nat) (small : j ≤ 416) :
    z.readU64 (ctx+UInt64.ofNat j) = v.readU64 (ctx+UInt64.ofNat j) := by
  have := f.hi
  have bound : (ctx+UInt64.ofNat j).toNat = ctx.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
  exact MemBytes.readU64_of_mem_eq (by omega) (fun x ge lt => same f x (by omega) (by omega))

theorem stamped (im : Stamp v ctx ip rec layout) : Stamp z ctx ip rec layout :=
  PlacementDepartureStamp.move im f.hi (fun j lo lt => same f j (by omega) (by omega))

theorem before (im : BytesAt v r rec.data) (hi : 0x400000000 ≤ r.toNat)
    (sep : r.toNat+rec.data.length ≤ a.toNat) : BytesAt z r rec.data := by
  have := f.hi
  have := f.lo
  exact FundEvent.move im (fun j ge lt => f.keep j (by omega) (.inl (by omega)))

theorem page (im : Image (input v) acc raw) (size : raw.data.length = 4393)
    (sep : a.toNat+157 ≤ (dataPtr acc).toNat ∨ (dataPtr acc).toNat+4393 ≤ a.toNat) :
    BytesAt z (dataPtr acc) raw.data := by
  have := f.hi
  have := f.lo
  have high : 0x400000000 ≤ (dataPtr acc).toNat := im.above
  have prior := (CollectTable.image im (show v.stackSp.toNat ≤ 0x400000000 by omega)).bytes
  exact FundEvent.move prior (fun j ge lt => f.keep j (by omega) (by omega))

omit f in
theorem booked (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (chosen : Chosen s p xs e i ip)
    (first : Frame s v m) (pricing : Frame v w n)
    (lo : v.stackSp.toNat ≤ ctx.toNat) (hi : ctx.toNat+424 ≤ 0x400000000)
    (ok : Valid e msg (rows s p xs) ip retained)
    (funds : Amounts msg ip retained cost total) :
    let a := position p xs i
    let out := PlacementPostingSlot.saved w a msg ip total
    Carry v out ctx a ∧ out.readU64 (a+53+84) = total ∧
      (out.readU32 (a+53+92)).toNat = number msg ip ∧ out.stackSp = w.stackSp := by
  have pos := (PlacementChosen.located h ready tail (compose first pricing) chosen).2
  have sz : ip.data.length = 157 := chosen.2.2.2.2.2.1
  have slot := PlacementDepartureSpan.selected chosen
  have high := (PlacementDepartureSpan.span h ready tail slot sz).high
  have bound := (PlacementPostingWire.bounds h ready tail chosen).2
  obtain ⟨amount,count,trace,keep⟩ :=
    PlacementPostingSlot.receipt pos.bytes sz ok funds (Nat.le_of_lt bound)
  have level := pricing.level
  exact ⟨⟨lo,hi,high,show w.stackSp.toNat ≤ v.stackSp.toNat by omega,trace.trans pricing.trace,
    fun j ge out => (keep j out).trans (pricing.keep j ge)⟩,amount,count,rfl⟩

end Program.PlacementDepartureCarry
