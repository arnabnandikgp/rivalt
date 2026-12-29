import BankRegFresh

namespace Program.BankRegTree
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}

inductive Kind where
  | root | child | page

def selector : Kind → Op
  | .root => .root
  | .child => .child
  | .page => .page

def sourceWidth : Kind → Ptr
  | .root => 64
  | .child | .page => 34

structure Shape (xs : List SerializedAccSpec) (pid : Pubkey) (len : Ptr) (kind : Kind) : Prop where
  fits : Fits xs len (selector kind)
  roles : BankRegFresh.Slots xs (selector kind)
  zero : (descriptor xs 2).lamports = 0
  parent : Field xs 1 (sourceWidth kind).toNat pid

variable {kind : Kind} {pid : Pubkey}

theorem arity (sh : Shape xs pid len kind) : xs.length = 4 := by
  rw [sh.fits.1]
  cases kind <;> rfl

theorem original (sh : Shape xs pid len kind) (i : Nat) (inside : i < xs.length) :
    (descriptor xs i).isDup = false := by
  have n := arity sh
  have cases : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 := by omega
  rcases cases with rfl|rfl|rfl|rfl
  · exact sh.roles.payer
  · exact sh.parent.original
  · cases kind <;> exact sh.roles.dst
  · cases kind <;> exact sh.roles.sys

theorem checked (zero : (descriptor xs 2).lamports = 0)
    (link : CreateFresh.Linked s (accPtr p xs 0) (accPtr p xs 2) (accPtr p xs 3)
      (row s p xs 0) (row s p xs 2) (row s p xs 3) (descriptor xs 2).lamports)
    (ok : body p xs len (selector kind) s = .ok () t) :
    Checked s (accPtr p xs 1) (OwnerPair.program p xs len) (sourceWidth kind) := by
  rw [zero] at link
  cases kind <;>
    simp only [selector,body,RegisterTree.issue,RegisterTree.root,RegisterChild.child,
      RegisterPageRoute.issue,Register.page,Register.preparePage,Register.layout,
      Register.directory,RegisterTree.slots,bind_ok_iff,OwnerContext.one,CreateFresh.fresh link] at ok
  all_goals
    obtain ⟨_,⟨_,rfl⟩,_,head,_⟩ := ok
    first
    | exact (BankObserved.header head).1
    | obtain ⟨_,first,_⟩ := head
      exact (BankObserved.header first).1

variable (h : BankObserved.Input s p xs len)
include h

theorem required (tag : Selector s p xs len (selector kind))
    (ok : RegisterWire.entry p s = .ok () t) :
    Shape xs (receiver s p xs len) len kind := by
  obtain ⟨fits,roles,empty,_⟩ := BankRegFresh.required h tag ok
  have link := BankRegFresh.linked h fits roles
  have cap : xs.length = 4 := by rw [fits.1];cases kind <;> rfl
  rw [route h tag fits] at ok
  have dst : BankRegAllocation.dest (selector kind) = 2 := by cases kind <;> rfl
  have sys : BankRegAllocation.system (selector kind) = 3 := by cases kind <;> rfl
  rw [dst,sys] at link
  rw [dst] at empty
  exact ⟨fits,roles,empty,BankDescriptor.passed h (by omega) (BankObserved.initial s)
    (checked empty link ok)⟩

theorem table (sh : Shape xs (receiver s p xs len) len kind) :
    Table s p xs len := ⟨h.wire,h.low,original sh⟩

theorem fresh (sh : Shape xs (receiver s p xs len) len kind) :
    CreateFresh.Linked s (accPtr p xs 0) (accPtr p xs 2) (accPtr p xs 3)
      (row s p xs 0) (row s p xs 2) (row s p xs 3) 0 := by
  have link := BankRegFresh.linked h sh.fits sh.roles
  rw [show BankRegAllocation.dest (selector kind) = 2 by cases kind <;> rfl,
    show BankRegAllocation.system (selector kind) = 3 by cases kind <;> rfl,sh.zero] at link
  exact link

end Program.BankRegTree
