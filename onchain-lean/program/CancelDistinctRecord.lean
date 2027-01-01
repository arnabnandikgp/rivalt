import CancelDistinctFinish

namespace Program.CancelDistinctRecord
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelAliasWindow (Window)
variable {s bank : SvmState} {ctx p len : Ptr}
variable {xs : List SerializedAccSpec} {m : Nat}
open BankTable (descriptor)
variable {r i : Ptr} {k : Key}
open AccountView (dataPtr)
variable {rec : Raw}
open CancelGateInput (slots)
open CancelPriorStart (before)
open CancelFinishInput (address)
variable {j : Nat}
open BankFundSpace (monotone)
open CancelArrivalRoute (Record)

/-- The execution record stays before every possible page, even if
intervening slots are just duplicate markers. -/
structure Fixed (bank : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (r : Ptr) (rec : Raw) : Prop where
  bytes : BytesAt bank r rec.data
  length : rec.data.length = 124
  width : (descriptor xs 5).dataLen.toNat = 124
  orig : (descriptor xs 5).isDup = false
  address : r = dataPtr (accPtr p xs 5)
  high : 0x400000000 ≤ r.toNat

variable (f : Fixed bank p xs r rec) (win : Window bank s p xs len ctx m)
include f win

theorem record (hi : ctx.toNat+424 ≤ 0x400000000) : Record s ctx r rec := by
  have bound : bank.stackSp.toNat ≤ 0x400000000 := win.view.bank.low
  have high := f.high
  have sp := win.lo
  have start : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  exact ⟨OwnerScratch.keepInput f.bytes (by omega) (GovernInput.below win.view.frame),
    f.length,by omega,by omega⟩

theorem apart (ge : 7 ≤ j) (lt : j < xs.length) (orig : (descriptor xs j).isDup = false)
    (sz : (BankTable.record bank p xs j).data.length = 4393) :
    r.toNat+124 ≤ (dataPtr (accPtr p xs j)).toNat ∧
      (dataPtr (accPtr p xs j)).toNat+4393 < 2^64 := by
  have h := win.view.bank
  have left := BankSpan.bounds h.wire (BankTable.member (show 5 < xs.length by omega)) f.orig
  have right := BankSpan.bounds h.wire (BankTable.member lt) orig
  have fit := (BankLayout.slot h.wire (BankTable.member lt) orig).2.2.2.2
  have sep := monotone h (i:=5+1) (j:=j) (by omega) (Nat.le_of_lt lt)
  have endAt := left.limit
  rw [f.width] at endAt
  rw [BankTable.size] at sz
  rw [f.address,right.data]
  omega

end Program.CancelDistinctRecord
