import BankCashShape

namespace Program.BankCashView
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape

def dataRows (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Rows :=
  let a := BankTable.record s p xs
  ⟨a 0,a 1,a 2,a 3,a 4,a 5,a 6,a 7,a 8⟩

/- Runtime contracts are required only for the well formed prefix. The serializer
supplies alias markers for the whole table, including trailing witness slots. -/
structure Profile (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (r : Runtime) (keys : Nat → Key) (w : Bool) : Prop where
  wire : BankObserved.Input s p xs len
  selector : Selector s p xs len w
  id : BankWire.program s p xs len = r.clearing
  classic : r.token = CreateDomainToken.classic
  canonical : BankAlias.Canonical xs keys
  passive : Shape xs (receiver s p xs len) → ∀ i, i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 6 ∨ i = 7 →
    (descriptor xs i).isExecutable = 0
  addr : Shape xs (receiver s p xs len) → Responses s (layout p xs len) r (dataRows s p xs)
  room : 1104 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  top : s.stackSp.toNat ≤ STACK_MEM_HI.toNat

variable (h : Profile s p xs len r keys w) (cnt : 9 ≤ xs.length) (sh : Shape xs (receiver s p xs len))
include h cnt sh

theorem slot (hi : i < 9) :
    BankSlot.Slot s (accPtr p xs i) (BankTable.record s p xs i) (descriptor xs i).lamports :=
  (BankSlot.setup h.wire.wire h.wire.low (BankTable.member (by omega)) (original sh hi)).1

theorem image (hi : i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 6 ∨ i = 7) :
    GovernInput.Image s (accPtr p xs i) (BankTable.record s p xs i) :=
  (slot h cnt sh (i := i) (by omega)).image h.wire.low (by
    change ((descriptor xs i).isExecutable != 0) = false
    rw [h.passive sh _ hi];rfl)

theorem linked : Images s (layout p xs len) r (dataRows s p xs) := by
  have pid := (BankLayout.instruction h.wire.wire h.wire.low).2.2
  rw [h.id] at pid
  have a := slot h cnt sh (i := 0) (by decide)
  have t := slot h cnt sh (i := 8) (by decide)
  refine ⟨pid,h.classic,a.info,a.signer,(slot h cnt sh (i := 5) (by decide)).info,
    t.info,t.executable,?_,image h cnt sh (i := 1) (by decide),image h cnt sh (i := 2) (by decide),
    image h cnt sh (i := 3) (by decide),image h cnt sh (i := 4) (by decide),
    image h cnt sh (i := 6) (by decide),image h cnt sh (i := 7) (by decide),
    BankTable.size.trans sh.domain.width,BankTable.size.trans sh.margin.width,
    BankTable.size.trans sh.ledger.width,BankTable.size.trans sh.token.mint.size,
    BankTable.size.trans sh.token.vault.size,BankTable.size.trans sh.token.wallet.size⟩
  obtain ⟨_,base,_,_,fit⟩ := BankLayout.slot h.wire.wire
    (BankTable.member (i := 8) (by omega)) sh.token.program
  change s.stackSp.toNat ≤ (accPtr p xs 8+UInt64.ofNat 3).toNat
  rw [u64_add_ofNat_toNat_noWrap (by omega)]
  exact Nat.le_trans h.wire.low (by omega)

theorem distinct : (dataRows s p xs).w.account.key ≠ (dataRows s p xs).v.account.key := by
  change BankWire.identity (descriptor xs 7).key ≠ BankWire.identity (descriptor xs 6).key
  rw [h.canonical.named _ (by omega) sh.token.wallet.orig,h.canonical.named _ (by omega) sh.token.vault.orig]
  intro eq
  have dup := (h.canonical.repeated 7 (by omega)).mpr ⟨6,by decide,eq.symm⟩
  rw [sh.token.wallet.orig] at dup
  contradiction

end Program.BankCashView
