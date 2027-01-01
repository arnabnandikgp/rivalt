import PlacementPostingPrice

namespace Program.PlacementPostingSettle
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

def commit (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (ip : Raw)
    (i ctx prior total : Ptr) :=
  let msg := BankWire.message s p xs len
  write p len xs i ctx prior (word ip 137) total (rev msg) (ident msg)
    (generation msg) (fee msg) (byte (rows s p xs).order 9)

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (chosen : Chosen s p xs e i ip) (fr : Frame s v used)
    (ok : Valid e (BankWire.message s p xs len) (rows s p xs) ip prior)
include h ready tail chosen fr ok

theorem run (ctx total : Ptr) :
    settle s p len xs i ctx prior (word ip 137) total v =
      if rev (BankWire.message s p xs len) = 0xffffffffffffffff then .err 6025 v
      else commit s p len xs ip i ctx prior total v := by
  obtain ⟨im,_,page,_⟩ := PlacementRequestImage.reads h ready tail chosen fr
  have lenBound : (rows s p xs).order.data.length = 6349 := ready.2.2.2.2.2
  have size := PlaceShape.fits ok.1
  obtain ⟨revision,id⟩ := PlacementPackedTrailer.read im ok.1
  have bump : loadU8 (dataPtr (slots p xs len).order) 9 v =
      .ok (byte (rows s p xs).order 9) v := by
    rw [RouteRule.byteLoad]
    exact congrArg (fun n => SvmStep.ok n v) (AccountImage.asByte page.bytes 9 (by omega))
  have gen : loadU64 (OwnerPair.message p xs) 108 v =
      .ok (generation (BankWire.message s p xs len)) v := by
    rw [RouteRule.wordLoad,generation,PlaceTerms.word,← read64 im 108 (by omega),UInt64.ofNat_toNat]
    rfl
  have fx : loadU64 (OwnerPair.message p xs) 84 v =
      .ok (fee (BankWire.message s p xs len)) v := by
    rw [RouteRule.wordLoad,fee,PlaceTerms.word,← read64 im 84 (by omega),UInt64.ofNat_toNat]
    rfl
  have sufficient := PlacementPostingPrice.previous ok
  have cover : SolanaM.require (decide (prior ≤ word ip 137)) 6013 v = .ok () v := by
    rw [decide_eq_true sufficient];rfl
  rw [settle,endArgs,bind revision,bind id,bind gen,bind bump]
  let r := rev (BankWire.message s p xs len)
  by_cases exhausted : r = 0xffffffffffffffff
  · rw [ite_eq_left exhausted,refused (show SolanaM.require (r != 0xffffffffffffffff) 6025 v =
      .err 6025 v by rw [exhausted];rfl)]
  · rw [ite_eq_right exhausted,bind (show SolanaM.require (r != 0xffffffffffffffff) 6025 v =
      .ok () v by rw [bne_iff_ne.mpr exhausted];rfl),bind cover,bind fx]
    rfl

end Program.PlacementPostingSettle
