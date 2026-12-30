import BankCashImage

namespace Program.BankCashTerms
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
open CashEntry CashPlan
variable {b : Balances}
open BankCashAdmission CashEffects

/- Specify admission by a relation on balances, independent of the guard,
the instruction interpreter and the response trace. -/
def Terms (r : Runtime) (y : Rows) (n : Ptr) (w : Bool) (b : Balances) :=
  byte y.w 108 = 1 ∧ byte y.v 108 = 1 ∧ Records y ∧
  CashAccounts.authorized r (context y) ∧ CashEntry.effects (balances y) b n w

def Conserved (a b : Balances) :=
  a.wallet.toNat + a.funds.vault.toNat = b.wallet.toNat + b.funds.vault.toNat ∧
  a.wallet.toNat + a.funds.cash.toNat = b.wallet.toNat + b.funds.cash.toNat ∧
  a.funds.active.toNat - a.funds.cash.toNat = b.funds.active.toNat - b.funds.cash.toNat ∧
  a.funds.vault.toNat - a.funds.active.toNat = b.funds.vault.toNat - b.funds.active.toNat ∧
  Custody.backed b.funds = true

theorem valid (a : Terms r y n w b) (slot : Ptr) :
    CashHost.Valid r y n slot w b := by
  obtain ⟨_,_,rec,auth,delta⟩ := a
  have eq : CashEntry.execute r (context y) (balances y) n w (CashHost.host slot (balances y)) =
      some (b,slot) := by
    cases w <;> exact (CashEntry.execute_iff rfl).mpr ⟨auth,delta,rfl⟩
  exact ⟨rec,auth,((CashHost.outcome ..).mp eq).2.1⟩

theorem terms (ok : CashHost.Valid r y n s.slot w b) (ordinary : CashProjection.Ordinary y) :
    Terms r y n w b := by
  have eq := (CashHost.outcome r y n s.slot s.slot w b).mpr ⟨ok.2.1,ok.2.2,rfl⟩
  refine ⟨ordinary.wallet,ordinary.vault,ok.1,ok.2.1,?_⟩
  cases w <;> exact ((CashEntry.execute_iff rfl).mp eq).2.1

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (r : Runtime) (keys : Nat → Key) (w : Bool) :=
  xs.length = 9 ∧ 16 ≤ len.toNat ∧ Shape xs (receiver s p xs len) ∧
    BankAlias.Distinct keys xs.length ∧ CashWitness.Direct (dataRows s p xs).m w ∧
    ∃ b, Terms r (dataRows s p xs) (units s p xs len) w b

def Output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (r : Runtime) (w : Bool) :=
  let a := dataRows s p xs
  let n := units s p xs len
  BankRetain.Preserved s post p xs len BankCashImage.writes ∧
    ∃ b, Terms r a n w b ∧ Conserved (balances a) b ∧
      Effect s post (layout p xs len) a n w b ∧
      records post p xs = CashWire.apply (rows a) b ∧
      CashHost.run r a (args s p xs len) s.slot = CashHost.receipt a n s.slot w b

end Program.BankCashTerms
