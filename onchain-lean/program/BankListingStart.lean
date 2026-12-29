import BankCreationCarry

namespace Program.BankListingStart
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open GovernRoute (root)
open CreateList (payer cfg domainPtr marketPtr statePtr system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}
variable {v : SvmState} {mb sb : UInt8} {k : Nat}

abbrev number (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  u32 (args s p xs len) 8
abbrev cross (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  u8 (args s p xs len) 12
abbrev first (t v : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (mb : UInt8) :=
  CreateListBank.First t v (payer p xs) (marketPtr p xs) (system p xs)
    (OwnerPair.program p xs len) (OwnerPair.message p xs) mb
abbrev second (t v w : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (sb : UInt8) :=
  CreateListBank.Second t v w (payer p xs) (statePtr p xs) (system p xs)
    (OwnerPair.program p xs len) sb

structure Shape (xs : List SerializedAccSpec) (pid : Pubkey) (len : Ptr) : Prop where
  fits : Fits xs len .listing
  parent : BankParents.Parents xs pid
  market : Valid xs 3 5
  state : Valid xs 4 5

/-- The second search reuses the original descriptor array above the
current stack pointer. Frame its writes at the caller's scratch boundary. -/
abbrev boundaryState (t v : SvmState) := {v with stackSp := t.stackSp}

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : Prop where
  bank : BankInput s p xs len e keys .listing
  room : 848 ≤ s.stackSp.toNat
  authority : Shape xs (receiver s p xs len) len → Parents s p xs len e
  market : Shape xs (receiver s p xs len) len → ∀ t, root p xs len s = .ok () t →
    BankRegSearch.Service t (CreateListBank.args t (OwnerPair.message p xs)) (payer p xs)
      (marketPtr p xs) (system p xs) (OwnerPair.program p xs len) (CreateListBank.buf t) 2 83 e
      (row s p xs 0) (row s p xs 3) (row s p xs 5) (CreateListHost.marketSeeds (number s p xs len))
  one : Shape xs (receiver s p xs len) len → ∀ t v mb, root p xs len s = .ok () t →
    first t v p xs len mb → Call t v (payer p xs) (marketPtr p xs) 83
  state : Shape xs (receiver s p xs len) len → ∀ t v mb, root p xs len s = .ok () t →
    first t v p xs len mb →
    BankRegSearch.Service v (CreateListBank.swap t v) (payer p xs) (statePtr p xs)
      (system p xs) (OwnerPair.program p xs len) (CreateListBank.buf t) 2 51 e
      (row s p xs 0) (row s p xs 4) (row s p xs 5) (CreateListHost.stateSeeds (number s p xs len))
  two : Shape xs (receiver s p xs len) len → ∀ t v w mb sb, root p xs len s = .ok () t →
    first t v p xs len mb → second t v w p xs len sb →
      Call (boundaryState t v) w (payer p xs) (statePtr p xs) 51

theorem unique {pid : Pubkey} (sh : Shape xs pid len) : BankOriginal.Unique xs := by
  have cnt : xs.length = 6 := sh.fits.1
  intro i hi
  have rank : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 := by omega
  rcases rank with rfl|rfl|rfl|rfl|rfl|rfl
  · exact sh.parent.first
  · exact sh.parent.config.original
  · exact sh.parent.domain.original
  · exact sh.market.1.dst
  · exact sh.state.1.dst
  · exact sh.state.1.sys

theorem required (h : Context s p xs len e keys) (ok : CreateWire.entry p s = .ok () post) :
    Shape xs (receiver s p xs len) len := by
  have fits := BankCreateExtra.required h.bank.wire h.bank.selector ok
  have cnt : xs.length = 6 := fits.1
  rw [route h.bank.wire h.bank.selector fits] at ok
  simp only [body,CreateList.parts,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff] at ok
  obtain ⟨t,auth,_,⟨_,rfl⟩,a,one,_,two,_⟩ := ok
  obtain ⟨parents,f⟩ := BankParents.authority h.bank.wire (by omega) auth
  obtain ⟨g,m,y,zero,_,same⟩ := BankSetupFresh.required h.bank.wire f (by omega)
    (by omega : 3 < xs.length) (by omega : 5 < xs.length) one
  subst a
  obtain ⟨_,d,_,z,_⟩ := BankSetupFresh.required h.bank.wire f (by omega)
    (by omega : 4 < xs.length) (by omega : 5 < xs.length) two
  exact ⟨fits,parents,⟨⟨g,m,y⟩,zero⟩,⟨⟨g,d,y⟩,z⟩⟩

end Program.BankListingStart
