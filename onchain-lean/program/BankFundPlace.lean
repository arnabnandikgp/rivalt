import BankFundScope

namespace Program.BankFundPlace
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable BankSetupMap ObserveFundBank
variable {v w z : SvmState} {acc : Bool} {b : UInt8} {k q d m g pid : Ptr} {keys : Nat → Key}
open BankFundSpace BankFundScope
variable (h : BankObserved.Input s p xs len) (count : xs.length = 9)
    (pre : Prefix xs (receiver s p xs len))

theorem index (acc : Bool) : 6 ≤ atIndex acc ∧ atIndex acc ≤ 7 := by cases acc <;> decide

include h count pre

theorem separate (orig : (descriptor xs (atIndex acc)).isDup = false) :
    (AccountView.keyPtr (accPtr p xs 3)).toNat+32 ≤
    (AccountView.dataPtr (accPtr p xs (atIndex acc))).toNat := by
  have range := index acc
  have left := (BankFundSpace.slot h (i := 3) (by omega) pre.2.market.original).key
  have right := (BankFundSpace.slot h (by omega) orig).data
  have mid := prior h (j := atIndex acc) (by omega) (by omega) pre.2.market.original
  omega

theorem earlier (orig : (descriptor xs (atIndex acc)).isDup = false)
    (lo : (accPtr p xs 1).toNat ≤ k.toNat)
    (hi : k.toNat < (accPtr p xs (atIndex acc)).toNat) :
    Outside (accPtr p xs 0) (accPtr p xs (atIndex acc)) (ObserveFundRecord.space acc) k := by
  have range := index acc
  have start := BankFundSpace.slot h (i := 0) (by omega) pre.1.first
  have left := start.pad
  have coin := start.funds
  have right := (BankFundSpace.slot h (by omega) orig).owner
  change _ ≤ (accPtr p xs 1).toNat at left
  unfold Outside inSpanNat
  constructor <;> omega

theorem suffix (orig : (descriptor xs (atIndex acc)).isDup = false)
    (lo : (accPtr p xs (atIndex acc+1)).toNat ≤ k.toNat) :
    Outside (accPtr p xs 0) (accPtr p xs (atIndex acc)) (ObserveFundRecord.space acc) k := by
  have range := index acc
  have start := BankFundSpace.slot h (i := 0) (by omega) pre.1.first
  have left := prior h (j := atIndex acc) (by omega) (by omega) pre.1.first
  have coin := start.funds
  have tail := BankFundSpace.slot h (by omega) orig
  have stop := tail.pad
  have right := tail.owner
  have size : (ObserveFundRecord.space acc).toNat ≤ 283 := by cases acc <;> decide
  unfold Outside inSpanNat
  constructor <;> omega

theorem complete (orig : (descriptor xs (atIndex acc)).isDup = false)
    (serve : ∀ b w, openAt t w p xs len acc b → Invoked t w p xs acc)
    (yes : create p xs len acc t = .ok () u) : Invoked t u p xs acc := by
  obtain ⟨b,w,op,last⟩ := opened yes
  have := index acc
  exact saved (serve _ _ op) (BankFundSpace.slot h (by omega) orig) (separate h count pre orig) last

theorem retained (orig : (descriptor xs (atIndex acc)).isDup = false)
    (level : t.stackSp.toNat ≤ ACC_MEM_LO.toNat) (call : Invoked t u p xs acc)
    (idx : 1 ≤ i) (before : i < atIndex acc) (first : (descriptor xs i).isDup = false) :
    BankFrame.same t u (accPtr p xs i) 88 := by
  have := index acc
  have slot := BankFundSpace.slot h (by omega) first
  have low := slot.low
  have left := monotone h idx (by omega)
  have right := prior h before (by omega) first
  intro pos l r
  exact call.frame.keep pos (by omega) (earlier h count pre orig (by omega) (by omega))

theorem kept (orig : (descriptor xs (atIndex acc)).isDup = false)
    (level : t.stackSp.toNat ≤ ACC_MEM_LO.toNat) (call : Invoked t u p xs acc)
    (idx : atIndex acc < i) (last : i < xs.length) (lo : (accPtr p xs i).toNat ≤ k.toNat) :
    u.mem k = t.mem k := by
  have low := (BankFundSpace.slot h (Nat.lt_trans idx last) orig).low
  have left := monotone h (i := atIndex acc+1) idx (Nat.le_of_lt last)
  have move := monotone h (Nat.le_of_lt idx) (Nat.le_of_lt last)
  exact call.frame.keep k (by omega) (suffix h count pre orig (by omega))

end Program.BankFundPlace
