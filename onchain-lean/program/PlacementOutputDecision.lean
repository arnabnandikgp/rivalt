import PlacementOutputSaved

namespace Program.PlacementOutputDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankTail (Tail rest)
open PlacementBankInput (rows slots)
open PlacementBankStep (Ready)
open AccountView (dataPtr keyPtr)
open CollectSequence (bind refused)
open PlacementChosen (Chosen cursor)
open PlacementTickPass (position)
open PlacementDepartureSpan (span selected apart)
open PlacementSiteGate (Admissible Prepared)
open PlacementRequestTerms (Valid)
open PlacementPostingSlot (number)
open PlacementDepartureInput (record)
open PlacementDepartureStart (Start margin)
open PlacementDepartureSteps (depart movement afterCounters)
open PlacementDepartureGate (AllowedExit EventStep)
open PlacementDepartureClear (clear counters)
variable {s t u v w y z : SvmState} {p len ctx i height total cost retained : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {ip : Raw} {k : Key} {b : UInt8} {m n : Nat}

open PlacementDepartureResult (Result)
open PlacementDepartureSpan (table)
open Governance (asBytes)

open PlacementOutputLayout (page ownerKey actorKey Layout)
variable {j : Ptr} {data : Bytes}

open PlacementOutputWindow (Stable)
open PlacementOutputLayout (layout)
open PlacementPackedTrailer (rev ident)
open PlaceBinding (generation)
open PlaceWritten (Sources)
variable {msg : Bytes} {book : PlacementBank.Rows}

open PlacementOutputBank (Bank)
open PlacementPostingStore (finish)

open PlacementSiteGate (Service)
open PlacementContextData (Inputs)
open PlacementRequestRoute (prepare post)
open PlacementContext (base)
open PlacementPackedCheck (Allowed)
open PlacementPostingPrice (Price Amounts)
open PlacementOutputSaved (Saved)
variable {q bfr : SvmState} {mask : Ptr}

def Granted (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (ip : Raw) (retained : Ptr) :=
  let msg := BankWire.message s p xs len
  word ip 149 = 0 ∧ rev msg ≠ 0xffffffffffffffff ∧
    (∃ cost total, Price msg (rows s p xs).risk ip retained cost total) ∧
    AllowedExit s p len xs e ip

def booked (s y : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (i : Ptr) (ip : Raw) (total : Ptr) :=
  PlacementPostingSlot.saved y (position p xs i) (BankWire.message s p xs len) ip total

def Completed (s v w : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (ctx i : Ptr)
    (e : Governance.Env) (ip : Raw) (retained : Ptr) :=
  let msg := BankWire.message s p xs len
  ∃ y m n cost total u t,
    let z := booked s y p len xs i ip total
    m ≤ 1888 ∧ 96 ≤ n ∧ n ≤ 192 ∧ Frame s v m ∧ Frame v y n ∧
    Price msg (rows s p xs).risk ip retained cost total ∧ Amounts msg ip retained cost total ∧
    Start s v z p len xs ctx i total e ip ∧ z.stackSp = y.stackSp ∧
    Result s z u t p len xs e ip ∧ Saved s t w p len xs cost total

theorem amounts {a : Ptr} {risk : Raw} (data : BytesAt s a msg) (size : 152 ≤ msg.length)
    (price : Price msg risk ip retained cost total) : Amounts msg ip retained cost total := by
  have quote : PlacementPostingPrice.charge msg risk ip retained =
      some ((cost.toNat : Int),(total.toNat : Int)) := PlacementCharge.exactQuote.mpr price
  obtain ⟨c,n,priceEq,totalEq,_,funds⟩ := PlacementPostingPrice.funded data size quote
  have costEq : cost = c := UInt64.toNat_inj.mp (by omega)
  have countEq : total = n := UInt64.toNat_inj.mp (by omega)
  rw [costEq,countEq]
  exact funds

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (chosen : Chosen s p xs e i ip) (facts : Inputs s q bfr z p len xs e mask i k b)
    (room : 2720 ≤ s.stackSp.toNat)
    (allow : Allowed e (rows s p xs).ma (BankWire.message s p xs len) (rest s p xs) mask)
    (admissible : Admissible e (rows s p xs) ip (rest s p xs))
    (op : prepare p len xs i (base bfr) z = .ok () v)
    (receipt : Prepared s z v p len xs e ip i mask (base bfr))
    (ok : Valid e (BankWire.message s p xs len) (rows s p xs) ip retained)
include h ready tail chosen facts room allow admissible op receipt ok

theorem commit (pricing : Frame v y n) (hi : n ≤ 192)
    (funds : Amounts (BankWire.message s p xs len) ip retained cost total) :
    let a := booked s y p len xs i ip total
    Start s v a p len xs (base bfr) i total e ip ∧ a.stackSp = y.stackSp ∧
      640 ≤ a.stackSp.toNat := by
  obtain ⟨start,same⟩ :=
    PlacementDepartureStart.start h ready tail chosen facts (by omega) allow admissible op
      receipt ok pricing hi funds
  obtain ⟨m,small,first⟩ := PlacementPostingFrame.preserved h ready tail chosen facts (by omega) op receipt
  have l := first.level
  have d := pricing.level
  exact ⟨start,same,by unfold booked;rw [same];omega⟩

theorem accepted (run : post s p len xs mask i (base bfr) retained v = .ok () w) :
    Granted s p len xs e ip retained ∧ Completed s v w p len xs (base bfr) i e ip retained := by
  obtain ⟨y,m,n,firstBound,lo,hi,first,pricing,_,_,iff⟩ :=
    PlacementPostingDecision.result h ready tail chosen facts (by omega) ok op receipt
  obtain ⟨dust,revision,cost,total,price,funds,finished⟩ := (iff w).mp run
  obtain ⟨start,level,space⟩ :=
    commit h ready tail chosen facts room allow admissible op receipt ok pricing hi funds
  obtain ⟨u,t,result,stored⟩ :=
    PlacementOutputSaved.receipt h ready tail chosen first start ok space finished
  exact ⟨⟨dust,revision,⟨cost,total,price⟩,result.allowed⟩,
    y,m,n,cost,total,u,t,firstBound,lo,hi,first,pricing,price,funds,start,level,result,stored⟩

theorem decision :
    (∃ w, post s p len xs mask i (base bfr) retained v = .ok () w) ↔
      Granted s p len xs e ip retained := by
  constructor
  · rintro ⟨w,run⟩
    exact (accepted h ready tail chosen facts room allow admissible op receipt ok run).1
  · rintro ⟨dust,revision,⟨cost,total,price⟩,gates⟩
    obtain ⟨y,m,n,_,_,hi,first,pricing,_,_,iff⟩ :=
      PlacementPostingDecision.result h ready tail chosen facts (by omega) ok op receipt
    have funds := amounts (PlacementRequestImage.reads h ready tail chosen first).1
      (PlaceShape.fits ok.1) price
    obtain ⟨start,_,space⟩ :=
      commit h ready tail chosen facts room allow admissible op receipt ok pricing hi funds
    obtain ⟨w,finished⟩ :=
      (PlacementOutputSaved.decision h ready tail chosen first start ok space cost).mpr gates
    exact ⟨w,(iff w).mpr ⟨dust,revision,cost,total,price,funds,finished⟩⟩

end Program.PlacementOutputDecision
