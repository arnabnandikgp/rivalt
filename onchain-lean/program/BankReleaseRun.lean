import BankReleaseShape

namespace Program.BankReleaseRun
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankWire
open SetupDispatch (advance)
variable {a : ReleaseRoute.Slots} {count n extra : Ptr} {m : Nat}

open BankWithdrawalCursor
open scoped Classical
variable {seen : Ptr} {q : UInt8}

open BankReleaseWire BankReleaseTail BankReleaseKeys

theorem cleanRun (ok : BankReleaseWire.run a n count extra t = .ok () post) : extra = 0 := by
  by_cases bad : extra = 0
  · exact bad
  simp only [BankReleaseWire.run,Release.run,beq_iff_eq,ite_eq_right bad,
    bind_ok_iff,require_ok_iff,Bool.false_eq_true,false_and,
    and_false,exists_false] at ok

theorem direct :
    ReleaseRoute.execute a n count =
      (ReleaseRoute.inspect a >>= fun _ => BankReleaseWire.run a n count 0) := by
  simp only [ReleaseRoute.execute,ReleaseRoute.paid,ReleaseRoute.setup,
    ReleaseRoute.inspect,BankReleaseWire.run,Release.run,beq_self_eq_true,ite_true,GovernRole.assoc]
  rfl

theorem fits (h : BankObserved.Input s p xs len) (ok : ReleaseSigned.entry p s = .ok () post) :
    Fits xs := by
  obtain ⟨a,b⟩ := limits h.wire
  by_cases few : xs.length < 7
  · rw [a few] at ok;contradiction
  by_cases many : 255 < xs.length
  · rw [b many] at ok;contradiction
  exact ⟨by omega,by omega⟩

theorem passed (h : BankObserved.Input s p xs len) (tag : Selector s p xs len)
    (ok : ReleaseSigned.entry p s = .ok () post) :
    16 ≤ len.toNat ∧ ∃ t, ReleaseRoute.inspect (layout p xs len) s = .ok () t := by
  rw [route h tag (fits h ok),body,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨t,pre,rest⟩ := ok
  rw [bind_ok_iff,OwnerContext.one] at rest
  obtain ⟨_,yes,_⟩ := rest
  have wide := (require_ok_iff ..).mp yes
  exact ⟨UInt64.le_iff_toNat_le.mp (of_decide_eq_true wide.1),t,pre⟩

def units (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  CashDecoded.amount (BankCashWire.args s p xs len)

theorem routeAfter (h : BankObserved.Input s p xs len) (sel : Selector s p xs len)
    (fit : Fits xs) (wide : 16 ≤ len.toNat) (f : Frame s t used)
    (pre : ReleaseRoute.inspect (layout p xs len) s = .ok () t) :
    ReleaseSigned.entry p s =
      if _ : Clean xs then
        if _ : xs.length ≤ 71 then
          if _ : Fresh xs then
            BankReleaseWire.run (layout p xs len) (units s p xs len) (UInt64.ofNat xs.length) (flag xs) t
          else .err 6008 t
        else .err 6011 t
      else .err 2040 t := by
  have size : SolanaM.require (len >= 16) Err.invalidInstructionData t = .ok () t := by
    simp [SolanaM.require,UInt64.le_iff_toNat_le,wide];rfl
  have read : loadU64 (OwnerPair.message p xs) 8 t = .ok (units s p xs len) t := by
    simp only [loadU64,rawLoadU64,BankCashScan.amount h wide f,units]
  rw [route h sel fit,body,CollectSequence.bind pre,advance _ size,advance _ read]
  change (ReleaseSigned.witnesses (accPtr p xs 6) (UInt64.ofNat xs.length) >>= _) t = _
  simp only [Bind.bind,SolanaM.bind,outcome h f fit.1]
  by_cases a : Clean xs <;> by_cases b : xs.length ≤ 71 <;> by_cases c : Fresh xs <;>
    simp only [a,b,c,dite_true,dite_false]

end Program.BankReleaseRun
