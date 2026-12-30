import CashSigned
import CashDirect
import BankDomainSigned

namespace Program.BankCashWire
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankWire
open SetupDispatch (advance)

abbrev layout (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : Slots :=
  {CashRoute.slots p xs with pid := OwnerPair.program p xs len}

abbrev args (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  (message s p xs len).take 16

def Selector (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (w : Bool) :=
  (message s p xs len).take 8 = CashDecoded.tag w

def Fits (xs : List SerializedAccSpec) := 9 ≤ xs.length ∧ xs.length ≤ 255

theorem prefixSize (h : Selector s p xs len w) : 8 ≤ len.toNat := by
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  have eq := congrArg List.length h
  rw [List.length_take,show (CashDecoded.tag w).length = 8 by cases w <;> rfl] at eq
  omega

theorem request (h : Selector s p xs len w) (wide : 16 ≤ len.toNat) :
    CashDecoded.request (args s p xs len) w := by
  unfold args
  rw [CashDecoded.request,List.length_take,List.take_take]
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  exact ⟨by omega,h⟩

theorem limits (wire : ValidSerializedInput s p xs len) :
    (xs.length < 9 → CashSigned.entry p s = .err Err.notEnoughAccountKeys s) ∧
    (255 < xs.length → CashSigned.entry p s = .err 6011 s) := by
  have num : LeanSVM.Input.numAccounts p s = .ok (UInt64.ofNat xs.length) s := by
    simp only [LeanSVM.Input.numAccounts,rawLoadU64,wire.numAccsEq]
  have low : 9 ≤ UInt64.ofNat xs.length ↔ 9 ≤ xs.length := by
    rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
    rfl
  have high : UInt64.ofNat xs.length ≤ 255 ↔ xs.length ≤ 255 := by
    rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
    rfl
  constructor
  · intro short
    have bad : SolanaM.require (UInt64.ofNat xs.length >= 9) Err.notEnoughAccountKeys s =
        .err Err.notEnoughAccountKeys s := by
      simp [SolanaM.require,low,show ¬9 ≤ xs.length by omega];rfl
    rw [CashSigned.entry,advance _ num]
    simp only [Bind.bind,SolanaM.bind,bad]
  · intro many
    have good : SolanaM.require (UInt64.ofNat xs.length >= 9) Err.notEnoughAccountKeys s = .ok () s := by
      simp [SolanaM.require,low,show 9 ≤ xs.length by omega];rfl
    have bad : SolanaM.require (UInt64.ofNat xs.length <= 255) 6011 s = .err 6011 s := by
      simp [SolanaM.require,high,show ¬xs.length ≤ 255 by omega];rfl
    rw [CashSigned.entry,advance _ num,advance _ good]
    simp only [Bind.bind,SolanaM.bind,bad]

def body (x : Slots) (len count : Ptr) (w : Bool) : SolanaM Unit := do
  inspect x
  SolanaM.require (len >= 16) Err.invalidInstructionData
  let n ← loadU64 x.msg 8
  let extra ← CashSigned.remaining x.m x.tok count w
  Cash.move x.o x.d x.m x.l x.mint x.auth x.v x.w x.tok x.pid n count w extra

theorem accounts (x : Slots) :
    Cash.accounts x.o x.d x.m x.l x.mint x.auth x.v x.w x.tok x.pid = inspect x := by
  simp only [Cash.accounts,inspect,signer,checkTokens,GovernRole.assoc]

theorem route (h : BankObserved.Input s p xs len) (tag : Selector s p xs len w)
    (count : Fits xs) :
    CashSigned.entry p s = body (layout p xs len) len (UInt64.ofNat xs.length) w s := by
  obtain ⟨lo,hi⟩ := count
  have wide := prefixSize tag
  have num : LeanSVM.Input.numAccounts p s = .ok (UInt64.ofNat xs.length) s := by
    simp only [LeanSVM.Input.numAccounts,rawLoadU64,h.wire.numAccsEq]
  have a : SolanaM.require (UInt64.ofNat xs.length >= 9) Err.notEnoughAccountKeys s = .ok () s := by
    simp [SolanaM.require,UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64,lo];rfl
  have b : SolanaM.require (UInt64.ofNat xs.length <= 255) 6011 s = .ok () s := by
    simp [SolanaM.require,UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64,hi];rfl
  have c : SolanaM.require (len >= 8) Err.invalidInstructionData s = .ok () s := by
    simp [SolanaM.require,UInt64.le_iff_toNat_le,wide];rfl
  let sel : Ptr := if w then 0x22a16d949c4612b7 else 0xb6f2e15289c623f2
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  have head : s.readU64 (OwnerPair.message p xs) = sel := by
    apply (AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1 (by omega) _).mpr
    rw [show (message s p xs len).take 8 = CashDecoded.tag w from tag]
    unfold sel;cases w <;> decide
  have read : loadU64 (OwnerPair.message p xs) 0 s = .ok sel s := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero,head]
  have dir : (sel == 0x22a16d949c4612b7) = w := by unfold sel;cases w <;> decide
  have yes : Owner.check (w || sel == 0xb6f2e15289c623f2) s = .ok () s := by
    unfold sel;cases w <;> rfl
  unfold OwnerPair.message at read
  rw [CashSigned.entry,advance _ num,advance _ a,advance _ b,
    advance _ (ConstructiveCpiFwd.parse9_valid h.wire lo)]
  dsimp only
  rw [advance _ c,advance _ read,dir,advance _ yes,body,← accounts]
  rfl

end Program.BankCashWire
