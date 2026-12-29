import BankRegOutput

namespace Program.BankRegMark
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
open BankRegOutput
include h sh

theorem childResult (op : kind = .child) (hash : Registry.Digest)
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
  have auth := RegisterGuard.directory l.directory
  have cfg := auth.iff.mp ⟨_,yes⟩
  have f := auth.frame t yes
  have call := (svc.frame t b w yes op).1
  obtain ⟨addr,_,alloc⟩ := RegisterNode.paid (l.view.mapping t yes) ready op
  have read := l.inputs t b w yes op
  obtain ⟨bad,good⟩ := RegisterChildWrite.finish read l.directory.size alloc.zero b
  have valid : RegisterChild.valid (row s p xs 1) (field8 (args s p xs len)) (path (args s p xs len)) = true := by
    apply Classical.byContradiction
    intro no
    rw [bad no] at last
    contradiction
  obtain ⟨_,step,saved⟩ := good valid
  rw [last] at step
  cases step
  have width := (Registry.marked _ (path (args s p xs len)).toNat l.directory.size).2.1
  have store := BankRegWrite.both (parent := accPtr p xs 1) (dst := accPtr p xs 2) saved.writes width
  have size : (RegisterChild.record (row s p xs 1) (field8 (args s p xs len))
      (path (args s p xs len)) b).length = (34:Ptr).toNat := by
    have len : (row s p xs 1).data.length = 34 := l.directory.size
    simp [RegisterChild.record,RegisterChild.payload,field,len,Creation.zeros,Wire.width]
  obtain ⟨keep,logs⟩ := BankRegWrite.frame tab dst f call store size
  obtain ⟨length,im⟩ := BankRegWrite.header tab dst f call store (e := e) size (by decide) (by decide) alloc
  let id := path (args s p xs len)
  refine ⟨length,keep,Registry.mark (row s p xs 1) id.toNat,[],
    ?_,logs,saved.writes.left⟩
  rw [canonical h.input.tag sh.fits,BankRegAllocation.allRows s p sh.fits]
  exact (RegisterChild.host e hash (row s p xs 0) (row s p xs 1) (row s p xs 2)
    (row s p xs 3) (Registry.mark (row s p xs 1) id.toNat)
    (BankRegWrite.image s post p xs 2 34) (field8 (args s p xs len))
    (path (args s p xs len)) l.directory.size).mpr
    ⟨ready,cfg,valid,rfl,b,addr,im⟩

theorem pageResult (op : kind = .page) (hash : Registry.Digest)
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
  obtain ⟨t,b,w,yes,op,last⟩ := (RegisterPageRoute.run l.fresh _).mp ok
  have auth := RegisterGuard.directory l.directory
  have cfg := auth.iff.mp ⟨_,yes⟩
  have f := auth.frame t yes
  have call := (svc.frame t b w yes op).1
  obtain ⟨⟨ready,addr,_⟩,alloc⟩ := CreateSingle.allocation (l.mapping t yes) op
  have read := l.inputs t b w yes op
  obtain ⟨bad,good⟩ := RegisterPageFinish.finish read l.directory.size alloc.zero b
  have valid : RegisterPage.valid (row s p xs 1) (page (args s p xs len)) = true := by
    apply Classical.byContradiction
    intro no
    rw [bad no] at last
    contradiction
  obtain ⟨_,step,saved⟩ := good valid
  rw [last] at step
  cases step
  obtain ⟨u,writes,sp,_,emitted⟩ := saved.writes
  let id := page (args s p xs len)
  have width := (Registry.marked _ (Registry.biased id.toNat) l.directory.size).2.1
  have low := belowInput f call
  have above := Nat.le_trans low (Nat.le_trans tab.below (slot tab dst).high)
  have store := BankRegWrite.event writes.writes width sp above emitted
  have size := RegisterPage.size l.directory.size id b
  obtain ⟨keep,logs⟩ := BankRegWrite.frame tab dst f call store size
  obtain ⟨length,im⟩ := BankRegWrite.header tab dst f call store (e := e) size (by decide) (by decide) alloc
  refine ⟨length,keep,Registry.mark (row s p xs 1) (Registry.biased id.toNat),
    [RegisterPage.event (row s p xs 1) (row s p xs 2) id],?_,logs,?_⟩
  · rw [canonical h.input.tag sh.fits,BankRegAllocation.allRows s p sh.fits]
    exact (RegisterPage.host ..).mpr ⟨ready,cfg,valid,rfl,rfl,b,addr,im⟩
  · have prior := writes.writes.left
    have inside := Nat.lt_trans (show 1 < 2 by decide) dst
    have parent : w.stackSp.toNat ≤ (AccountView.dataPtr (accPtr p xs 1)).toNat :=
      Nat.le_trans low (Nat.le_trans tab.below (slot tab inside).high)
    exact OwnerScratch.keepInput prior (by rw [sp];exact parent)
      (show OwnerScratch.Below u post post.stackSp from ⟨rfl,emitted.keep⟩)

end Program.BankRegMark
