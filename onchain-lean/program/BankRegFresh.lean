import BankRegSettlement
import BankDescriptor

namespace Program.BankRegFresh
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankSetupLedger BankSingleRent
open BankAuthority CreateBank
variable {xs : List SerializedAccSpec} {op : Op} {e : Env} {hash : Registry.Digest}
open BankRegAllocation BankTable

structure Slots (xs : List SerializedAccSpec) (op : Op) : Prop where
  payer : (descriptor xs 0).isDup = false
  dst : (descriptor xs (dest op)).isDup = false
  sys : (descriptor xs (system op)).isDup = false

abbrev check (p : Ptr) (xs : List SerializedAccSpec) (op : Op) :=
  Create.fresh (accPtr p xs 0) (accPtr p xs (dest op)) (accPtr p xs (system op))

abbrev Ready (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (op : Op) :=
  CreateFresh.Ready (row s p xs 0) (row s p xs (dest op)) (row s p xs (system op)) 0

theorem indices (fits : Fits xs len op) :
    0 < xs.length ∧ dest op < xs.length ∧ system op < xs.length := by
  rw [fits.1]
  cases op <;> decide

theorem start (ok : BankRegRoute.body p xs len op s = .ok () t) :
    GovernProof.Success (check p xs op s) := by
  cases op <;>
    simp only [BankRegRoute.body,RegisterTree.issue,RegisterPageRoute.issue,Register.page,
      Register.preparePage,Register.cross,Register.residual,Register.prepareResidual,
      Register.position,Register.execution,bind_ok_iff,OwnerContext.one] at ok
  all_goals
    obtain ⟨v,fresh,_⟩ := ok
    first
    | exact ⟨v,fresh⟩
    | obtain ⟨w,fst,_⟩ := fresh
      exact ⟨w,fst⟩

variable (h : BankObserved.Input s p xs len)
include h

theorem shape (fits : Fits xs len op) (ok : check p xs op s = .ok () t) : Slots xs op := by
  obtain ⟨payer,dst,sys⟩ := indices fits
  simp only [check,Create.fresh,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireSigner_ok_iff,requireWritable_ok_iff] at ok
  obtain ⟨_,⟨a,rfl⟩,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,⟨b,rfl⟩,_,⟨_,rfl⟩,_,⟨c,rfl⟩,_⟩ := ok
  exact ⟨BankShape.original (BankDescriptor.valid h payer) a,
    BankShape.original (BankDescriptor.valid h dst) b,
    BankShape.original (BankDescriptor.valid h sys) c⟩

theorem linked (fits : Fits xs len op) (slots : Slots xs op) :
    CreateFresh.Linked s (accPtr p xs 0) (accPtr p xs (dest op)) (accPtr p xs (system op))
      (row s p xs 0) (row s p xs (dest op)) (row s p xs (system op))
      (descriptor xs (dest op)).lamports := by
  obtain ⟨payer,dst,sys⟩ := indices fits
  have a := (BankSlot.setup h.wire h.low (member payer) slots.payer).1
  have b := (BankSlot.setup h.wire h.low (member dst) slots.dst).1
  have y := (BankSlot.setup h.wire h.low (member sys) slots.sys).1
  exact ⟨a.info,b.info,y.info,a.signer,a.writable,b.writable,y.executable,b.executable,
    b.balance,by rw [BankTable.size];exact UInt64.toNat_lt _⟩

theorem required (tag : Selector s p xs len op) (ok : RegisterWire.entry p s = .ok () t) :
    Fits xs len op ∧ Slots xs op ∧ (descriptor xs (dest op)).lamports = 0 ∧
      Ready s p xs op := by
  have fits := BankRegExtra.required h tag ok
  rw [BankRegRoute.route h tag fits] at ok
  obtain ⟨v,paid⟩ := start ok
  have slots := shape h fits paid
  have ready := ((CreateFresh.fresh (linked h fits slots)).mp paid).1
  have zero := ready.2.2.2.1
  rw [zero] at ready
  exact ⟨fits,slots,zero,ready⟩

end Program.BankRegFresh
