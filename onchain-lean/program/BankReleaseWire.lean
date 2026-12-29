import ReleaseSigned
import ReleaseReject
import BankWithdrawalDispatch

namespace Program.BankReleaseWire
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankWire
open SetupDispatch (advance)
variable {a : ReleaseRoute.Slots} {count n extra : Ptr} {m : Nat}

abbrev layout (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : ReleaseRoute.Slots :=
  {ReleaseRoute.slots p xs with pid := OwnerPair.program p xs len}

def tag : Bytes := [249,107,76,14,37,168,161,101]

def Selector (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  (message s p xs len).take 8 = tag

def Fits (xs : List SerializedAccSpec) := 7 ≤ xs.length ∧ xs.length ≤ 255

theorem prefixSize (h : Selector s p xs len) : 8 ≤ len.toNat := by
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  have eq := congrArg List.length h
  rw [List.length_take,show tag.length = 8 by rfl] at eq
  omega

theorem request (h : Selector s p xs len) (wide : 16 ≤ len.toNat) :
    ReleaseRoute.request (BankCashWire.args s p xs len) := by
  rw [ReleaseRoute.request,BankCashWire.args,List.length_take,List.take_take]
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  exact ⟨by omega,h⟩

theorem limits (wire : ValidSerializedInput s p xs len) :
    (xs.length < 7 → ReleaseSigned.entry p s = .err Err.notEnoughAccountKeys s) ∧
    (255 < xs.length → ReleaseSigned.entry p s = .err 6011 s) := by
  have num : LeanSVM.Input.numAccounts p s = .ok (UInt64.ofNat xs.length) s := by
    simp only [LeanSVM.Input.numAccounts,rawLoadU64,wire.numAccsEq]
  have low : 7 ≤ UInt64.ofNat xs.length ↔ 7 ≤ xs.length := by
    rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
    rfl
  have high : UInt64.ofNat xs.length ≤ 255 ↔ xs.length ≤ 255 := by
    rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
    rfl
  constructor
  · intro short
    have bad : SolanaM.require (UInt64.ofNat xs.length >= 7) Err.notEnoughAccountKeys s =
        .err Err.notEnoughAccountKeys s := by
      simp [SolanaM.require,low,show ¬7 ≤ xs.length by omega];rfl
    rw [ReleaseSigned.entry,advance _ num]
    simp only [Bind.bind,SolanaM.bind,bad]
  · intro many
    have good : SolanaM.require (UInt64.ofNat xs.length >= 7) Err.notEnoughAccountKeys s = .ok () s := by
      simp [SolanaM.require,low,show 7 ≤ xs.length by omega];rfl
    have bad : SolanaM.require (UInt64.ofNat xs.length <= 255) 6011 s = .err 6011 s := by
      simp [SolanaM.require,high,show ¬xs.length ≤ 255 by omega];rfl
    rw [ReleaseSigned.entry,advance _ num,advance _ good]
    simp only [Bind.bind,SolanaM.bind,bad]


def run (a : ReleaseRoute.Slots) (n count extra : Ptr) :=
  Release.run a.d a.margin a.pos a.layout a.record a.ledger a.pid n count extra

def body (a : ReleaseRoute.Slots) (msg len count : Ptr) : SolanaM Unit := do
  ReleaseRoute.inspect a
  SolanaM.require (len >= 16) Err.invalidInstructionData
  let n ← loadU64 msg 8
  let extra ← ReleaseSigned.witnesses a.ledger count
  run a n count extra

theorem route (h : BankObserved.Input s p xs len) (sel : Selector s p xs len)
    (count : Fits xs) :
    ReleaseSigned.entry p s = body (layout p xs len) (OwnerPair.message p xs) len
      (UInt64.ofNat xs.length) s := by
  obtain ⟨lo,hi⟩ := count
  have wide := prefixSize sel
  have num : LeanSVM.Input.numAccounts p s = .ok (UInt64.ofNat xs.length) s := by
    simp only [LeanSVM.Input.numAccounts,rawLoadU64,h.wire.numAccsEq]
  have a : SolanaM.require (UInt64.ofNat xs.length >= 7) Err.notEnoughAccountKeys s = .ok () s := by
    simp [SolanaM.require,UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64,lo];rfl
  have b : SolanaM.require (UInt64.ofNat xs.length <= 255) 6011 s = .ok () s := by
    simp [SolanaM.require,UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64,hi];rfl
  have c : SolanaM.require (len >= 8) Err.invalidInstructionData s = .ok () s := by
    simp [SolanaM.require,UInt64.le_iff_toNat_le,wide];rfl
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  have head : s.readU64 (OwnerPair.message p xs) = 0x65a1a8250e4c6bf9 := by
    apply (AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _).mpr
    rw [show (message s p xs len).take 8 = tag from sel]
    rfl
  have read : loadU64 (OwnerPair.message p xs) 0 s = .ok 0x65a1a8250e4c6bf9 s := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero,head]
  have yes : Owner.check ((0x65a1a8250e4c6bf9:Ptr) == 0x65a1a8250e4c6bf9) s = .ok () s := rfl
  unfold OwnerPair.message at read
  rw [ReleaseSigned.entry,advance _ num,advance _ a,advance _ b,advance _ (h.wire.parse7_valid lo)]
  dsimp only
  rw [advance _ c,advance _ read,advance _ yes,body]
  rfl

end Program.BankReleaseWire
