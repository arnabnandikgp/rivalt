import BankRegWrite

namespace Program.BankRegOutput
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
open BankRegWrite
variable (h : Runtime s p xs len e keys kind)
    (sh : Shape xs (receiver s p xs len) len kind)

def extent : Kind → Nat
  | .root => 0
  | _ => 34

def Output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (kind : Kind) (e : Env) (hash : Registry.Digest) :=
  let a := row s p xs
  let n := BankRegAllocation.space (selector kind)
  let created := BankRegWrite.image s post p xs 2 n
  post.readU64 (accPtr p xs 2 + ABI.accDataLenOffset) = n ∧
  Only s post p xs 2 n (extent kind) ∧
  ∃ parent events,
    Registry.dispatch e hash (args s p xs len) (records s p xs) =
      some ([a 0,parent,created,a 3],events) ∧
    post.logs = (OwnerTriple.logged s events).logs ∧
    BytesAt post (AccountView.dataPtr (accPtr p xs 1)) parent.data

include h sh

theorem rootResult (op : kind = .root) (hash : Registry.Digest)
    (ok : RegisterWire.entry p s = .ok () post) :
    Output s post p xs len kind e hash := by
  subst kind
  have tab := BankRegTree.table h.input.wire sh
  have count := arity sh
  have dst : 2 < xs.length := by omega
  have l := link h sh hash
  have svc := h.services sh
  simp only [Services] at svc
  simp only [Linked,selector] at l
  rw [route h.input.wire h.input.tag sh.fits] at ok
  simp only [body,selector] at ok
  obtain ⟨ready,t,b,w,yes,op,last⟩ := (RegisterTree.run l.view _).mp ok
  have auth := RegisterGuard.layout l.layout
  have cfg := auth.iff.mp ⟨_,yes⟩
  have f := auth.frame t yes
  have call := (svc.frame t b w yes op).1
  obtain ⟨addr,_,alloc⟩ := RegisterNode.paid (l.view.mapping t yes) ready op
  have read := l.inputs t b w yes op
  obtain ⟨bad,good⟩ := RegisterRootEntry.finish read l.layout.size alloc.zero b
  have valid : RegisterRoot.valid (row s p xs 1) (field8 (args s p xs len)) (shard (args s p xs len)) := by
    apply Classical.byContradiction
    intro no
    rw [bad no] at last
    contradiction
  obtain ⟨_,step,saved⟩ := good valid
  rw [last] at step
  cases step
  have store := single (parent := accPtr p xs 1) saved
  have size : (RegisterRoot.record (field (row s p xs 1) 42 4)
      (field8 (args s p xs len)) (shard (args s p xs len)) b).length = (34:Ptr).toNat := by
    have len : (row s p xs 1).data.length = 64 := l.layout.size
    simp [RegisterRoot.record,RegisterRoot.payload,field,len,Creation.zeros,Wire.width]
  obtain ⟨keep,logs⟩ := BankRegWrite.frame tab dst f call store size
  obtain ⟨length,im⟩ := BankRegWrite.header tab dst f call store (e := e) size (by decide) (by decide) alloc
  refine ⟨length,keep,row s p xs 1,[],?_,logs,?_⟩
  · rw [canonical h.input.tag sh.fits,BankRegAllocation.allRows s p sh.fits]
    exact (RegisterRoot.host ..).mpr ⟨ready,cfg,valid,b,addr,im⟩
  · exact CreateStore.preserved saved read.layout (.inr (by rw [l.layout.size];exact read.left))

end Program.BankRegOutput
