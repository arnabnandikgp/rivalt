import MakerQuoteAccess

namespace Program.MakerQuoteSigned
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRoute (gate prepare Select update)
open MakerQuoteBank (Context)
open MakerWire (row)
open MakerDynamic (data)
open BankWire (message)
open GovernInput GovernCheck
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
  {e : MakerRule.Env} {keys : Nat → Key}
variable (h : Context s p xs len e keys)
open MakerQuoteAccess (Ready Prepared)
open MakerQuoteRule (quote response)
variable {bs : Bytes}

def Expected (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerRule.Env) (keys : Nat → Key) (bs : Bytes) :=
  BankAlias.Distinct keys xs.length ∧
    quote e (message s p xs len) (BankTable.records s p xs) = some bs

abbrev status (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : MakerRule.Env) :=
  MakerQuoteRead.status e (message s p xs len) (row s p xs 0) (row s p xs 1)

abbrev bytes (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  response (message s p xs len) (row s p xs 0) (row s p xs 1)

theorem size {bank : List Raw} {args : Bytes} (ok : quote e args bank = some bs) :
    bank.length = 2 := by
  rcases bank with _|⟨b,_|⟨a,_|⟨z,rest⟩⟩⟩ <;> simp [quote] at *

theorem rows (two : xs.length = 2) :
    BankTable.records s p xs = [row s p xs 0,row s p xs 1] := by
  rw [BankTable.records,two]
  rfl

theorem request (two : xs.length = 2) :
    quote e (message s p xs len) (BankTable.records s p xs) = some bs ↔
      Select s p len xs ∧ Prepared s p xs len e ∧ status s p xs len e = none ∧
      bs = bytes s p xs len := by
  rw [rows two]
  have width : (message s p xs len).length = len.toNat := BankWire.length ..
  simp [quote,guard,Option.bind_eq_some_iff,Select,Prepared,Ready,status,MakerQuoteRead.status,
    bytes,width,two,and_assoc]
  grind

include h

theorem decision :
    Expected s p xs len e keys bs ↔ xs.length = 2 ∧ BankOriginal.Unique xs ∧ Select s p len xs ∧
      Prepared s p xs len e ∧ status s p xs len e = none ∧ bs = bytes s p xs len := by
  rw [Expected,← BankAlias.distinct h.serial]
  constructor
  · rintro ⟨orig,ok⟩
    have two : xs.length = 2 := by rw [← BankTable.count (s := s) (p := p)];exact size ok
    exact ⟨two,orig,(request two).mp ok⟩
  · rintro ⟨two,orig,valid⟩
    exact ⟨orig,(request two).mpr valid⟩

end Program.MakerQuoteSigned
