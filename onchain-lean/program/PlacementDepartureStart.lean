import PlacementDepartureMovement

namespace Program.PlacementDepartureStart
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

open PlacementDepartureRemoval (AllowedMove Removal)

open PlacementDepartureMovement (Moved)
open PlacementSiteGate (Admissible Prepared)
open PlacementContextData (Inputs)
open PlacementRequestRoute (prepare)
open PlacementContext (base)
variable {y bfr : SvmState} {b : UInt8}

def margin (p len : Ptr) (xs : List SerializedAccSpec) := dataPtr (slots p xs len).ma

def covered (e : Governance.Env) (msg : Bytes) (ma ip rec layout : Raw) (extra : List Raw) :=
  Cross.accountSet extra (required e msg ma ip rec layout)

structure Start (s v out : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (ctx i total : Ptr) (e : Governance.Env) (ip : Raw) : Prop where
  frame : Carry v out ctx (position p xs i)
  data : Input s out p len xs ctx e ip (rows s p xs).exec (rows s p xs).layout
  good : Admitted ip (rows s p xs).exec (rows s p xs).layout
  amount : out.readU64 (position p xs i+53+84) = total
  count : (out.readU32 (position p xs i+53+92)).toNat = number (BankWire.message s p xs len) ip
  coverage : full out ctx = covered e (BankWire.message s p xs len)
    (rows s p xs).ma ip (rows s p xs).exec (rows s p xs).layout (rest s p xs)
  ma : BytesAt out (margin p len xs) (rows s p xs).ma.data
  width : (rows s p xs).ma.data.length = 1698
  high : 0x400000000 ≤ (margin p len xs).toNat
  sep : (margin p len xs).toNat+1698 ≤ (record p len xs).toNat

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (chosen : Chosen s p xs e i ip)
include h ready tail chosen

theorem parent (first : Frame s v m) (f : Carry v z ctx (position p xs i)) :
    BytesAt z (margin p len xs) (rows s p xs).ma.data ∧
    (rows s p xs).ma.data.length = 1698 ∧ 0x400000000 ≤ (margin p len xs).toNat ∧
    (margin p len xs).toNat+1698 ≤ (record p len xs).toNat := by
  have fixed := PlacementRawEntry.input h ready.1
  have tab := PlacementDepartureSpan.table h ready tail
  have im := PlacementBankInput.images fixed
  have span := PlacementDepartureSpan.span h ready tail (selected chosen)
    (show ip.data.length = 157 from chosen.2.2.2.2.2.1)
  have sep : (margin p len xs).toNat+1698 ≤ (record p len xs).toNat :=
    BankTable.next tab fixed.ma fixed.exec.index
  have high : 0x400000000 ≤ (margin p len xs).toNat :=
    (PlacementBankInput.slot fixed (i:=7) (by decide)).high
  have last : (record p len xs).toNat+124 ≤ (position p xs i).toNat := span.record
  have bytes : BytesAt v (margin p len xs) (rows s p xs).ma.data := (after im.ma first).bytes
  exact ⟨PlacementDepartureCarry.before f bytes high (by rw [im.maSize];omega),im.maSize,high,sep⟩

theorem start (facts : Inputs s t bfr u p len xs e mask i k b)
    (room : 2488 ≤ s.stackSp.toNat)
    (allow : Allowed e (rows s p xs).ma (BankWire.message s p xs len) (rest s p xs) mask)
    (admitIp : Admissible e (rows s p xs) ip (rest s p xs))
    (op : prepare p len xs i (base bfr) u = .ok () v)
    (receipt : Prepared s u v p len xs e ip i mask (base bfr))
    (ok : Valid e (BankWire.message s p xs len) (rows s p xs) ip retained)
    (pricing : Frame v y n) (priceBound : n ≤ 192)
    (funds : Amounts (BankWire.message s p xs len) ip retained cost total) :
    let out := PlacementPostingSlot.saved y (position p xs i) (BankWire.message s p xs len) ip total
    Start s v out p len xs (base bfr) i total e ip ∧ out.stackSp = y.stackSp := by
  obtain ⟨m,small,first⟩ :=
    PlacementPostingFrame.preserved h ready tail chosen facts (by omega) op receipt
  obtain ⟨w,older,read,_,tracked,known,bank,post⟩ := receipt
  have low := Nat.le_trans post.1.stack bank.view.lo
  have hi := bank.data.limit
  obtain ⟨f,amount,count,level⟩ :=
    PlacementDepartureCarry.booked h ready tail chosen first pricing low hi ok funds
  obtain ⟨_,_,run⟩ := (PlacementTickPass.decision h ready tail chosen facts (by omega)).mp op
  have space : 408 ≤ y.stackSp.toNat := by
    have := pricing.level
    have := first.level
    omega
  have good := admitIp.2.2.1
  have data := PlacementDepartureInput.input h ready tail chosen bank (run w read).2 good post f
    (by rw [level];exact space)
  obtain ⟨ma,size,high,sep⟩ := parent h ready tail chosen first f
  have coverage := PlacementDepartureCoverage.complete f allow tracked known post
  exact ⟨⟨f,data,good,amount,count,Bool.eq_iff_iff.mpr coverage,ma,size,high,sep⟩,level⟩

end Program.PlacementDepartureStart
