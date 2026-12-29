import BankRegService

namespace Program.BankRegBank
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
open BankRegTree BankRegAuth GovernInput BankSetupSpace BankSetupRegion RegisterTree
variable {kind : Kind} {n : Ptr} {used : Nat} {b : UInt8} {w : SvmState}
open BankRegScratch BankRegRead
variable {keys : Nat → Key}

def Services (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (kind : Kind) : Prop :=
  let x := slots p xs len
  let a := row s p xs
  let bs := args s p xs len
  match kind with
  | .root => BankRegService.Node s x (root x) e (a 0) (a 2) (a 3)
      (RegisterRoot.seeds (a 1) (field8 bs) (shard bs))
  | .child => BankRegService.Node s x (RegisterChild.child x) e (a 0) (a 2) (a 3)
      (RegisterChild.seeds (a 1) (field8 bs) (path bs))
  | .page => BankRegService.Page s x e (a 0) (a 2) (a 3)
      (RegisterPage.seeds (a 1) (page bs))

structure Runtime (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) (kind : Kind) : Prop where
  input : Inputs s p xs len e kind
  canonical : BankAlias.Canonical xs keys
  room : 672 ≤ s.stackSp.toNat
  services : Shape xs (receiver s p xs len) len kind → Services s p xs len e kind

variable (h : Runtime s p xs len e keys kind) (sh : Shape xs (receiver s p xs len) len kind)
include h sh

theorem link (hash : Registry.Digest) : Linked s p xs len (selector kind) e hash := by
  have initial := h.input.wire
  have fresh := BankRegTree.fresh initial sh
  have room := h.room
  have service := h.services sh
  have count := arity sh
  have tab := BankRegTree.table initial sh
  have dst : 2 < xs.length := by omega
  have data := BankRegTerms.payload initial h.input.tag sh.fits
  cases kind with
  | root =>
    have auth := BankRegAuth.layout h.input sh rfl
    simp only [Services] at service
    refine ⟨initial.wire,count,rfl,data,BankRegService.view (used := 96) fresh service ?_,
      auth,BankSetupSpace.before tab (Nat.zero_le 2) dst,
      BankSetupSpace.before tab (Nat.le_refl 2) dst,?_⟩
    · intro v yes
      have f := (RegisterGuard.layout auth).frame _ yes
      have := f.level
      exact ⟨f,layoutRent yes,rootArea (by omega) _⟩
    · intro v b w yes op
      exact rootRead h.input sh rfl yes (service.frame v b w yes op).1
  | child =>
    have auth := BankRegAuth.directory h.input sh (by intro bad;cases bad)
    simp only [Services] at service
    refine ⟨initial.wire,count,rfl,data,BankRegService.view (used := 168) fresh service ?_,
      auth,?_⟩
    · intro v yes
      have f := (RegisterGuard.directory auth).frame _ yes
      have := f.level
      exact ⟨f,directoryRent yes,childArea (by omega) _⟩
    · intro v b w yes op
      exact childRead h.input sh rfl yes (service.frame v b w yes op).1
  | page =>
    have auth := BankRegAuth.directory h.input sh (by intro bad;cases bad)
    simp only [Services] at service
    refine ⟨initial.wire,count,rfl,data,fresh,?_,auth,?_⟩
    · intro v yes
      have f := (RegisterGuard.directory auth).frame _ yes
      have := f.level
      exact BankRegService.page fresh service yes f (by omega)
    · intro v b w yes op
      have lev := ((RegisterGuard.directory auth).frame _ yes).level
      obtain ⟨call,stack⟩ := service.frame v b w yes op
      exact pageRead h.input sh rfl yes call (by omega)

theorem distinct :
    (row s p xs (BankRegAllocation.dest (selector kind))).account.key ≠ (row s p xs 0).account.key := by
  have uniq := original sh
  have count := arity sh
  rw [show BankRegAllocation.dest (selector kind) = 2 by cases kind <;> rfl,
    BankAlias.named h.canonical uniq (i := 2) (by omega),
    BankAlias.named h.canonical uniq (i := 0) (by omega)]
  exact Ne.symm ((BankAlias.distinct h.canonical).mp uniq 2 (by omega) 0 (by decide))

end Program.BankRegBank
