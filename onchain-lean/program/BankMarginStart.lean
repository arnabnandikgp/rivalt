import BankCreateTerms

namespace Program.BankMarginStart
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved
open CreateMargin (payer domainPtr dst system)
variable {w post : SvmState} {b : UInt8}

structure BankInput (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) (op : Op) : Prop where
  wire : BankObserved.Input s p xs len
  selector : Selector s p xs len op
  id : BankWire.program s p xs len = e.runtime.clearing
  canonical : BankAlias.Canonical xs keys
  passive : ∀ i, i < xs.length → (descriptor xs i).isDup = false →
    (descriptor xs i).owner = receiver s p xs len → (descriptor xs i).isExecutable = 0

def Start (xs : List SerializedAccSpec) (len : Ptr) :=
  Fits xs len .margin ∧ Valid xs 2 3

def Shape (xs : List SerializedAccSpec) (pid : Pubkey) (len : Ptr) :=
  Start xs len ∧ Field xs 1 82 pid

abbrev number (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  u32 (args s p xs len) 8

abbrev mode (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  u8 (args s p xs len) 12

abbrev opened (s w : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (b : UInt8) :=
  CreateSingle.Opened s (CreateMargin.args s (payer p xs) (OwnerPair.message p xs)) w
    (payer p xs) (dst p xs) (system p xs) (OwnerPair.program p xs len) (CreateMargin.buf s) 3 1698 b

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : Prop where
  bank : BankInput s p xs len e keys .margin
  room : 512 ≤ s.stackSp.toNat
  service : Start xs len →
    BankRegSearch.Service s (CreateMargin.args s (payer p xs) (OwnerPair.message p xs))
      (payer p xs) (dst p xs) (system p xs) (OwnerPair.program p xs len)
      (CreateMargin.buf s) 3 1698 e (row s p xs 0) (row s p xs 2) (row s p xs 3)
      (CreateMargin.seeds (row s p xs 0) (number s p xs len))
  frame : Start xs len → ∀ b w, opened s w p xs len b →
    Call s w (payer p xs) (dst p xs) 1698 ∧ w.stackSp.toNat+424 = s.stackSp.toNat
  lookup : Shape xs (receiver s p xs len) len → ∀ b w, opened s w p xs len b →
    let d := row s p xs 1
    GovernCheck.Derives e d [Creation.seed "domain",field d 10 2]
      (GovernLookup.domainResult w (domainPtr p xs) (OwnerPair.program p xs len))

theorem unique {pid : Pubkey} (sh : Shape xs pid len) : BankOriginal.Unique xs := by
  have cnt : xs.length = 4 := sh.1.1.1
  intro i hi
  have rank : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 := by omega
  rcases rank with rfl|rfl|rfl|rfl
  · exact sh.1.2.1.payer
  · exact sh.2.original
  · exact sh.1.2.1.dst
  · exact sh.1.2.1.sys

theorem area (room : 160 ≤ s.stackSp.toNat) (g msg : Ptr) :
    BankRegSearch.Area s (CreateMargin.args s g msg) (CreateMargin.buf s) := by
  let q := CreateMargin.buf s
  have top : q.toNat + 160 ≤ s.stackSp.toNat := by
    unfold q CreateMargin.buf
    rw [u64_sub_toNat_noWrap (by exact room),show (160:Ptr).toNat = 160 by rfl]
    omega
  have start : OwnerScratch.Below s {s with stackSp := q} q := ⟨rfl,fun _ _ => rfl⟩
  have word := OwnerScratch.writeWord start 145 0x6e696772616d (by change q.toNat+145+8 ≤ _;omega)
  have first := OwnerScratch.writePair word 0 (q+145) 6 (by change q.toNat+0+16 ≤ _;omega)
  have second := OwnerScratch.writePair first 16 (AccountView.keyPtr g) 32 (by change q.toNat+16+16 ≤ _;omega)
  exact ⟨OwnerScratch.writePair second 32 (msg+8) 4 (by change q.toNat+32+16 ≤ _;omega),by change q.toNat+152 ≤ _;omega,rfl⟩

end Program.BankMarginStart
