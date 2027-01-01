import PlacementPostingSlot

namespace Program.PlacementPostingStore
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail)
open PlacementChosen (cursor Chosen)
open PlacementBranchStart (buffer)
open PlacementContextData (Inputs)
open MakerClock (ptr stamp)
variable {s t u v z : SvmState} {p len height mask i : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {rt : StartRule.Runtime} {keys : Nat → Key} {k : Key} {b : UInt8}
    {ip : Raw} {used : Nat}

open PlacementPositionRoute (request)
open PlacementBankTail (count)
open PlacementBranchStart (endArgs)
open PlacementContext (base state)
open CollectSequence (bind)
variable {ctx slot now prior : Ptr}

open PlacementBankTail (rest)
open PlacementTickPass (position tick)
open LaneCashLeg (inspect spent)
open PlacementContextView (Known)
open PlacementRequestPass (Stable)
variable {w : SvmState}

open PlacementSiteGate (Prepared)
open PlacementRequestRoute (prepare post)
open PlacementRequestTerms (Valid)
open PlacementMemberDecision (kind)

open PlacementPackedTrailer (rev ident)
open CollectSequence (refused)
variable {y : SvmState} {total aggregate : Ptr}

open PlacementPostingRoute (assess route settle)
open PlacementWireReceipt (expected)
open PlaceBinding (generation)
variable {msg : Bytes} {book : PlacementBank.Rows}

open PlacementPostingPrice (fee charge Price Amounts)
open PlacementPostingRoute (write)

open PlacementSlotResult (store)
open PlacementPostingSettle (commit)
variable {cost : Ptr}

open PlacementPostingSlot (saved)

def finish (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (i ctx cost total : Ptr) :
    SolanaM Unit := do
  let x := slots p xs len
  let msg := BankWire.message s p xs len
  PlacementDeparture.finish ctx (dataPtr x.ma) (dataPtr x.exec) (position p xs i+53)
  PlacementOutput.write (dataPtr x.order) (OwnerPair.message p xs) (keyPtr x.ma) (dataPtr x.exec)
    (keyPtr x.actor) (ident msg) (generation msg) (rev msg+1) cost total
    (byte (rows s p xs).order 9) true

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (chosen : Chosen s p xs e i ip) (fr : Frame s v used)
    (ok : Valid e (BankWire.message s p xs len) (rows s p xs) ip prior)
include h ready tail chosen fr ok

theorem booked (ctx : Ptr)
    (funds : Amounts (BankWire.message s p xs len) ip prior cost total) :
    commit s p len xs ip i ctx prior total v = finish s p len xs i ctx cost total
      (saved v (position p xs i) (BankWire.message s p xs len) ip total) := by
  have data : BytesAt v (position p xs i) ip.data :=
    (PlacementChosen.located h ready tail fr chosen).2.bytes
  have store := PlacementPostingSlot.save data chosen.2.2.2.2.2.1 ok funds
  unfold PlacementPostingSlot.opening at store
  rw [commit,write,bind store,funds.posted]
  rfl

def priced (s v : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (ip : Raw) (i ctx : Ptr) :
    Option (Int × Int) → SvmStep Unit
  | none => .err 6012 v
  | some (risk,next) =>
    let msg := BankWire.message s p xs len
    if rev msg = 0xffffffffffffffff then .err 6025 v else
    let n := UInt64.ofNat next.toNat
    finish s p len xs i ctx (UInt64.ofNat risk.toNat) n (saved v (position p xs i) msg ip n)

theorem paid (ctx : Ptr) (room : 192 ≤ v.stackSp.toNat) :
    ∃ y n, 96 ≤ n ∧ n ≤ 192 ∧ Frame v y n ∧
    assess p len xs i (word ip 45) prior v = PlacementWireReceipt.finish y
      (charge (BankWire.message s p xs len) (rows s p xs).risk ip prior) ∧
    route s p len xs i ctx prior ip v = priced s y p len xs ip i ctx
      (charge (BankWire.message s p xs len) (rows s p xs).risk ip prior) := by
  have bank := PlacementPostingWire.bank h ready tail chosen fr room ok
  obtain ⟨y,n,lo,hi,frame,run⟩ := PlacementWireReceipt.run bank (word ip 45) prior
  refine ⟨y,n,lo,hi,frame,run,?_⟩
  change assess p len xs i (word ip 45) prior v = PlacementWireReceipt.finish y
    (charge (BankWire.message s p xs len) (rows s p xs).risk ip prior) at run
  cases q : charge (BankWire.message s p xs len) (rows s p xs).risk ip prior with
  | none =>
    rw [q] at run
    change assess p len xs i (word ip 45) prior v = .err 6012 y at run
    rw [route,refused run];rfl
  | some pair =>
    obtain ⟨risk,next⟩ := pair
    obtain ⟨c,m,rfl,rfl,_,funds⟩ := PlacementPostingPrice.funded bank.im bank.size q
    rw [q] at run
    simp only [PlacementWireReceipt.finish,Option.map_some,PlacementBudgetRead.output,
      Int.toNat_natCast,UInt64.ofNat_toNat] at run
    have later := compose fr frame
    rw [route,bind run,PlacementPostingSettle.run h ready tail chosen later ok,
      booked h ready tail chosen later ok _ funds,priced]
    simp only [Int.toNat_natCast,UInt64.ofNat_toNat]

end Program.PlacementPostingStore
