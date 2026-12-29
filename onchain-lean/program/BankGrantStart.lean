import BankRiskLayoutSigned
import CreateGrantEntry

namespace Program.BankGrantStart
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open GovernRoute (root)
open CreateGrant (payer cfg domainPtr marketPtr dst system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}

abbrev role (bs : Bytes) := u8 bs 8
abbrev holder (bs : Bytes) := FundReportInput.key32 bs 9
abbrev expiry (bs : Bytes) := u64 bs 41
abbrev listed (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  CreateGrant.belongs (domainPtr p xs) (marketPtr p xs) (OwnerPair.program p xs len)
def Auth (s t u : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  root p xs len s = .ok () t ∧ listed p xs len t = .ok () u
abbrev seeds (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  let bs := args s p xs len
  CreateGrant.seeds (row s p xs 2) (row s p xs 3) (role bs) (holder bs)
abbrev scratch (u : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  CreateGrant.args u (domainPtr p xs) (marketPtr p xs) (OwnerPair.message p xs)
abbrev opened (t u w : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (b : UInt8) :=
  CreateSingle.Opened t (scratch u p xs) w (payer p xs) (dst p xs)
    (system p xs) (OwnerPair.program p xs len) (CreateGrant.buf u) 5 88 b

structure Shape (xs : List SerializedAccSpec) (pid : Pubkey) (len : Ptr) : Prop where
  fits : Fits xs len .grant
  fresh : Valid xs 4 5
  parent : BankParents.Parents xs pid
  market : Field xs 3 83 pid

structure Runtime (u w : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Env) : Prop where
  call : Call u w (payer p xs) (dst p xs) 88
  room : 40 < w.stackSp.toNat
  aligned : w.stackSp.toNat % 8 = 0
  time : w.unixTimestamp.toBitVec.toInt = e.clock.time

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : Prop where
  bank : BankInput s p xs len e keys .grant
  room : 712 ≤ s.stackSp.toNat
  authority : Shape xs (receiver s p xs len) len → Parents s p xs len e
  market : Shape xs (receiver s p xs len) len → ∀ t, root p xs len s = .ok () t →
    GovernCheck.Derives e (row s p xs 3) [Creation.seed "market",field (row s p xs 3) 42 4]
      (GovernLookup.marketResult t (marketPtr p xs) (OwnerPair.program p xs len))
  service : Shape xs (receiver s p xs len) len → ∀ t u, Auth s t u p xs len →
    BankRegSearch.Service t (scratch u p xs) (payer p xs) (dst p xs) (system p xs)
      (OwnerPair.program p xs len) (CreateGrant.buf u) 5 88 e (row s p xs 0)
      (row s p xs 4) (row s p xs 5) (seeds s p xs len)
  frame : Shape xs (receiver s p xs len) len → ∀ t u b w, Auth s t u p xs len →
    opened t u w p xs len b → Runtime u w p xs e

theorem unique {pid : Pubkey} (sh : Shape xs pid len) : BankOriginal.Unique xs := by
  have cnt : xs.length = 6 := sh.fits.1
  intro i hi
  have rank : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 := by omega
  rcases rank with rfl|rfl|rfl|rfl|rfl|rfl
  · exact sh.parent.first
  · exact sh.parent.config.original
  · exact sh.parent.domain.original
  · exact sh.market.original
  · exact sh.fresh.1.dst
  · exact sh.fresh.1.sys

theorem checked (room : 88 ≤ t.stackSp.toNat) (ok : listed p xs len t = .ok () u) :
    Checked t (marketPtr p xs) (OwnerPair.program p xs len) 83 ∧ Frame t u 88 ∧ u.rent = t.rent := by
  simp only [listed,CreateGrant.belongs,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff] at ok
  obtain ⟨_,mk,_,rfl⟩ := ok
  exact BankCreationParent.market room mk

theorem required (h : Context s p xs len e keys) (ok : CreateWire.entry p s = .ok () post) :
    Shape xs (receiver s p xs len) len := by
  have fits := BankCreateExtra.required h.bank.wire h.bank.selector ok
  have cnt : xs.length = 6 := fits.1
  rw [route h.bank.wire h.bank.selector fits] at ok
  simp only [body,CreateGrant.parts,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨t,auth,v,fresh,u,second,_⟩ := ok
  obtain ⟨parents,f⟩ := BankParents.authority h.bank.wire (by omega) auth
  obtain ⟨a,d,y,zero,_,same⟩ := BankSetupFresh.required h.bank.wire f (by omega)
    (by omega : 4 < xs.length) (by omega : 5 < xs.length) fresh
  subst v
  have mk := checked (by have := f.level;have := h.room;omega) second
  exact ⟨fits,⟨⟨a,d,y⟩,zero⟩,parents,BankDescriptor.passed h.bank.wire (by omega) f mk.1⟩

end Program.BankGrantStart
