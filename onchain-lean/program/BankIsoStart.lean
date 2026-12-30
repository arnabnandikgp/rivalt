import BankGrantSigned
import CreateIsoEntry

namespace Program.BankIsoStart
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open CreateIso (payer marginPtr marketPtr dst system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}

abbrev sub (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  u16 (args s p xs len) 8
abbrev scratch (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  CreateIso.args s (marginPtr p xs) (marketPtr p xs) (OwnerPair.message p xs)
abbrev opened (s w : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (b : UInt8) :=
  CreateSingle.Opened s (scratch s p xs) w (payer p xs) (dst p xs)
    (system p xs) (OwnerPair.program p xs len) (CreateIso.buf s) 4 157 b
abbrev parent (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  Owner.requireMargin (payer p xs) (marginPtr p xs) (OwnerPair.program p xs len) 6006

structure Start (xs : List SerializedAccSpec) (len : Ptr) : Prop where
  fits : Fits xs len .isolated
  fresh : Valid xs 3 4

structure Shape (xs : List SerializedAccSpec) (pid : Pubkey) (len : Ptr) : Prop where
  start : Start xs len
  margin : Field xs 1 1698 pid
  market : Field xs 2 83 pid

structure Lookup (s w : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) : Prop where
  stored : e.runtime.derive (OwnerAdmission.parentSeed (row s p xs 0) (row s p xs 1))
    (byte (row s p xs 1) 9) =
    Address.margin w (payer p xs) (marginPtr p xs) (OwnerPair.program p xs len)
  canonical : GovernCheck.Derives e (row s p xs 1)
    (CreateIsoGuard.seeds (row s p xs 0) (row s p xs 1))
    (Address.margin w (payer p xs) (marginPtr p xs) (OwnerPair.program p xs len))
  market : ∀ t, parent p xs len w = .ok () t →
    GovernCheck.Derives e (row s p xs 2) [Creation.seed "market",field (row s p xs 2) 42 4]
      (GovernLookup.marketResult t (marketPtr p xs) (OwnerPair.program p xs len))

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : Prop where
  bank : BankInput s p xs len e keys .isolated
  room : 616 ≤ s.stackSp.toNat
  service : Start xs len →
    BankRegSearch.Service s (scratch s p xs) (payer p xs) (dst p xs) (system p xs)
      (OwnerPair.program p xs len) (CreateIso.buf s) 4 157 e (row s p xs 0)
      (row s p xs 3) (row s p xs 4)
      (CreateIso.seeds (row s p xs 1) (row s p xs 2) (sub s p xs len))
  frame : Start xs len → ∀ b w, opened s w p xs len b →
    Call s w (payer p xs) (dst p xs) 157 ∧ 192 ≤ w.stackSp.toNat
  lookup : Shape xs (receiver s p xs len) len → ∀ b w, opened s w p xs len b →
    Lookup s w p xs len e

theorem unique {pid : Pubkey} (sh : Shape xs pid len) : BankOriginal.Unique xs := by
  have cnt : xs.length = 5 := sh.start.fits.1
  intro i hi
  have rank : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 := by omega
  rcases rank with rfl|rfl|rfl|rfl|rfl
  · exact sh.start.fresh.1.payer
  · exact sh.margin.original
  · exact sh.market.original
  · exact sh.start.fresh.1.dst
  · exact sh.start.fresh.1.sys

theorem area (room : 160 ≤ s.stackSp.toNat) (p : Ptr) (xs : List SerializedAccSpec) :
    BankRegSearch.Area s (scratch s p xs) (CreateIso.buf s) := by
  let q := CreateIso.buf s
  have top : q.toNat + 160 ≤ s.stackSp.toNat := by
    unfold q CreateIso.buf
    rw [u64_sub_toNat_noWrap (by exact room),show (160:Ptr).toNat = 160 by rfl]
    omega
  have start : OwnerScratch.Below s {s with stackSp := q} q := ⟨rfl,fun _ _ => rfl⟩
  have word := RegisterLookup.writeFour start 145 0x6f7369 (by change q.toNat+145+4 ≤ _;omega)
  have a := OwnerScratch.writePair word 0 (q+145) 3 (by change q.toNat+0+16 ≤ _;omega)
  have d := OwnerScratch.writePair a 16 (AccountView.keyPtr (marginPtr p xs)) 32
    (by change q.toNat+16+16 ≤ _;omega)
  have m := OwnerScratch.writePair d 32 (AccountView.dataPtr (marketPtr p xs)+42) 4
    (by change q.toNat+32+16 ≤ _;omega)
  exact ⟨OwnerScratch.writePair m 48 (OwnerPair.message p xs+8) 2
    (by change q.toNat+48+16 ≤ _;omega),by change q.toNat+152 ≤ _;omega,rfl⟩

end Program.BankIsoStart
