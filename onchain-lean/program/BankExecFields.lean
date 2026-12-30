import BankExecPosition

namespace Program.BankExecFields
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved GovernInput
open BankSetupSpace BankSetupRegion CreateBank BankSetupMap
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
    {keys : Nat → Key} {i j k used : Nat} {q n : Ptr} {w post : SvmState} {b : UInt8}
open BankRegWindow BankRegMiddle
variable {op : Op} {g d pid sys buf count space : Ptr} {o a y : Raw} {seeds : List Bytes}
open BankRegAllocation BankExecWindow RegisterLookup GovernCheck
open BankExecStart
open RegisterPosition (ip dst margin)

open BankExecPosition
variable (h : Context s p xs len e keys hash)
include h

theorem required (ok : RegisterWire.entry p s = .ok () post) :
    Shape xs (receiver s p xs len) len := by
  have pre := start h.input.toBankInput ok
  have cnt : xs.length = 6 := pre.fits.1
  have idx : 4 < xs.length := by omega
  have input := fresh h.input.wire pre
  rw [route h.input.wire h.input.selector pre.fits] at ok
  simp only [body] at ok
  obtain ⟨b,w,t,v,op,saved,guard,_⟩ := (RegisterPosition.run input).mp ok
  have win := (window (prepared h.input pre) op saved).1
  simp only [RegisterPositionGuard.guards,bind_ok_iff,OwnerContext.one] at guard
  obtain ⟨t1,first,t2,second,last⟩ := guard
  have wire := h.input.wire
  have root := fieldAt wire idx (i := 1) (by decide) (by decide) win (readLayout first)
  have f := (RegisterGuard.layout (layoutView h pre op saved root)).frame _ first
  have one := BankRegMiddle.next wire idx win f
  have user := fieldAt wire idx (i := 2) (by decide) (by decide) one (readUser second)
  have g := (RegisterGuard.user (marginView h pre op saved root first user) 0 6005).frame _ second
  have two := BankRegMiddle.next wire idx one g
  simp only [RegisterPositionGuard.isolated,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff] at last
  obtain ⟨_,⟨_,rfl⟩,_,header,_⟩ := last
  exact ⟨pre,root,user,fieldAt wire idx (i := 3) (by decide) (by decide) two (BankObserved.header header).1⟩

theorem positionView (sh : Shape xs (receiver s p xs len) len)
    (opn : opened s w p xs len 4 b)
    (saved : RegisterExec.save (ip p xs) (dst p xs) b w = .ok () t) :
    RegisterPositionPlace.Context t (accPtr p xs 0) (lay p xs) (margin p xs)
      (ip p xs) (dst p xs) (pidAt p xs len) e (row s p xs 1) (row s p xs 2) (row s p xs 3) := by
  have wire := h.input.wire
  have count : xs.length = 6 := sh.start.fits.1
  have idx : 4 < xs.length := by omega
  have tab : Table s p xs len := ⟨wire.wire,wire.low,unique sh⟩
  obtain ⟨win,level⟩ := window (prepared h.input sh.start) opn saved
  have room := h.input.room
  have aligned := h.input.aligned
  have root := layoutView h sh.start opn saved sh.root
  have pos := BankRegMiddle.view wire idx (i := 3) (by decide) (by decide) win sh.position.original
    (h.input.passive 3 (by omega) sh.position.original sh.position.owner)
  refine ⟨⟨root,fun _ yes => marginView h sh.start opn saved sh.root yes sh.user,?_⟩,
    BankExecStart.layout tab idx win.stack,pos.info.address,by omega,by omega,
    separate tab (i := 1) (by decide) idx (n := 64) (by decide),
    BankSetupSpace.key tab (i := 3) (by decide) idx⟩
  intro u v yes ok
  have user := marginView h sh.start opn saved sh.root yes sh.user
  have f := (RegisterGuard.layout root).frame _ yes
  have g := (RegisterGuard.user user 0 6005).frame _ ok
  have lev1 := f.level
  have lev2 := g.level
  exact ⟨GovernInput.after (GovernInput.after root.info f) g,GovernInput.after user.info g,
    GovernInput.after (GovernInput.after pos f) g,keyAfter user.id g,root.size,user.size,
    BankTable.size.trans sh.position.width,by omega,h.address b w t u v opn saved yes ok sh.position⟩

end Program.BankExecFields
