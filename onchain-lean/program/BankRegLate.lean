import BankRegPrefix

namespace Program.BankRegLate
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
open BankRegTree BankRegAuth GovernInput BankSetupSpace BankSetupRegion RegisterTree
variable {kind : Kind} {n : Ptr} {used : Nat} {b : UInt8} {w : SvmState}
open BankRegScratch BankRegRead
variable {keys : Nat → Key}
open BankRegBank BankSetupLedger
open CreateBank BankSetupMap
variable {post : SvmState} {i : Nat} {bs par : Bytes} {events : List Bytes}
open BankRegTrial
variable {code : Ptr} {x : Slots} {plan : Plan} {o d y : Raw} {seeds : List Bytes}
open BankRegPrefix
variable (h : Runtime s p xs len e keys kind)

def Valid (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (kind : Kind) : Prop :=
  let a := row s p xs 1
  let bs := args s p xs len
  match kind with
  | .root => RegisterRoot.valid a (field8 bs) (shard bs)
  | .child => RegisterChild.valid a (field8 bs) (path bs) = true
  | .page => RegisterPage.valid a (page bs) = true

def Paid (s w : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (kind : Kind) (e : Env) :=
  let x := slots p xs len
  let n := BankRegAllocation.space (selector kind)
  let fee := cost s n
  fee ≤ funds s x.g ∧ Allocated w x.g x.dst x.pid n
    (row s p xs 0).account.key e.runtime.clearing (funds s x.g) fee

include h in
theorem invalid (hash : Registry.Digest)
    (fits : Fits xs len (selector kind))
    (ok : trial (slots p xs len) kind s = .ok b w)
    (err : finish (slots p xs len) kind b w = .err code post) :
    code = 6021 ∧ post = w ∧ ¬ Valid s p xs len kind ∧
      ∃ v, Paid s v p xs len kind e := by
  have sh := BankRegPrefix.required h.input.wire fits ok
  have l := link h sh hash
  cases kind with
  | root =>
    simp only [Linked,selector] at l
    obtain ⟨ready,t,bump,v,yes,op,rfl⟩ := openedNode l.view ok
    obtain ⟨_,paid,alloc⟩ := RegisterNode.paid (l.view.mapping t yes) ready op
    have read := l.inputs t bump v yes op
    obtain ⟨bad,good⟩ := RegisterRootEntry.finish read l.layout.size alloc.zero bump
    simp only [finish] at err
    have no : ¬ Valid s p xs len .root := by
      intro valid
      obtain ⟨_,pass,_⟩ := good valid
      rw [err] at pass
      contradiction
    rw [bad no] at err
    cases err
    exact ⟨rfl,rfl,no,_,paid,alloc⟩
  | child =>
    simp only [Linked,selector] at l
    obtain ⟨ready,t,bump,v,yes,op,rfl⟩ := openedNode l.view ok
    obtain ⟨_,paid,alloc⟩ := RegisterNode.paid (l.view.mapping t yes) ready op
    have read := l.inputs t bump v yes op
    obtain ⟨bad,good⟩ := RegisterChildWrite.finish read l.directory.size alloc.zero bump
    simp only [finish] at err
    have no : ¬ Valid s p xs len .child := by
      intro valid
      obtain ⟨_,pass,_⟩ := good valid
      rw [err] at pass
      contradiction
    rw [bad no] at err
    cases err
    exact ⟨rfl,rfl,no,_,paid,alloc⟩
  | page =>
    simp only [Linked,selector] at l
    obtain ⟨t,yes,op⟩ := openedPage l.fresh ok
    obtain ⟨⟨_,_,paid⟩,alloc⟩ := CreateSingle.allocation (l.mapping t yes) op
    have read := l.inputs t b w yes op
    obtain ⟨bad,good⟩ := RegisterPageFinish.finish read l.directory.size alloc.zero b
    simp only [finish] at err
    have no : ¬ Valid s p xs len .page := by
      intro valid
      obtain ⟨_,pass,_⟩ := good valid
      rw [err] at pass
      contradiction
    rw [bad no] at err
    cases err
    exact ⟨rfl,rfl,no,_,paid,alloc⟩

end Program.BankRegLate
