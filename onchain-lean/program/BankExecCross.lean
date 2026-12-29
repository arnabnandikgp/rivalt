import BankExecStart

namespace Program.BankExecCross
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
open RegisterCross (margin dst payer)

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : Prop where
  input : BankExecStart.Runtime s p xs len e keys .cross
  address : ∀ b w t, opened s w p xs len 2 b →
    RegisterExec.save (margin p xs) (dst p xs) b w = .ok () t →
    Field xs 1 1698 (receiver s p xs len) →
    let m := row s p xs 1
    Derives e m [Creation.seed "margin",field m 42 32,field m 74 4]
      (userResult t (margin p xs) (OwnerPair.program p xs len))

structure Shape (xs : List SerializedAccSpec) (pid : Pubkey) (len : Ptr) : Prop where
  start : Start xs len .cross
  user : Field xs 1 1698 pid

variable {rec : Pubkey}
theorem unique (sh : Shape xs rec len) : BankOriginal.Unique xs := by
  have cnt : xs.length = 4 := sh.start.fits.1
  intro i hi
  have rank : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 := by omega
  rcases rank with rfl|rfl|rfl|rfl
  · exact sh.start.roles.payer
  · exact sh.user.original
  · exact sh.start.roles.dst
  · exact sh.start.roles.sys

variable (h : Context s p xs len e keys)
include h

theorem required (ok : RegisterWire.entry p s = .ok () post) :
    Shape xs (receiver s p xs len) len := by
  have pre := start h.input.toBankInput ok
  have cnt : xs.length = 4 := pre.fits.1
  have input := fresh h.input.wire pre
  rw [route h.input.wire h.input.selector pre.fits] at ok
  simp only [body] at ok
  obtain ⟨b,w,t,u,op,saved,guard,_⟩ := (RegisterCross.run input).mp ok
  have win := (window (prepared h.input pre) op saved).1
  rw [RegisterCross.guards,bind_ok_iff,OwnerContext.one] at guard
  obtain ⟨_,yes,_⟩ := guard
  exact ⟨pre,fieldAt h.input.wire (j := 2) (i := 1) (by omega) (by decide) (by decide) win (readUser yes)⟩

theorem link (sh : Shape xs (receiver s p xs len) len) (hash : Registry.Digest) :
    Linked s p xs len .cross e hash := by
  have count : xs.length = 4 := sh.start.fits.1
  have idx : 2 < xs.length := by omega
  have input := h.input
  have wire := h.input.wire
  have tab : Table s p xs len := ⟨wire.wire,wire.low,unique sh⟩
  have pre : Prefix s p xs len 2 := prepared h.input sh.start
  have map := BankExecStart.mapping h.input sh.start (unique sh)
  simp only [dest,BankRegAllocation.system,BankRegWire.count,show 4-2 = (2:Nat) from rfl,
    show 4-1 = (3:Nat) from rfl,show 2-1 = (1:Nat) from rfl] at map
  simp only [Linked]
  constructor
  · exact wire.wire
  · exact count
  · exact BankRegTerms.payload wire input.selector sh.start.fits
  · exact map
  · intro b w op
    have call := (pre.frame b w op).1
    exact (accountKey tab (BankObserved.initial s) (j := 2) call idx
      (i := 1) (by decide) (by decide)).bytes
  · exact BankSetupSpace.key tab (i := 1) (by decide) idx
  · intro b w t op saved
    obtain ⟨win,level⟩ := window pre op saved
    have room := input.room
    constructor
    · exact BankExecStart.user h.input.toBankInput idx (i := 1) (by decide) (by decide)
        win (by omega) sh.user (h.address b w t op saved sh.user)
    · exact BankExecStart.layout tab idx win.stack
    have gap := separate tab (i := 1) (by decide) idx (n := 42) (by decide)
    unfold GovernRoute.data at gap
    have top := (AccountView.dataPtr (accPtr p xs 2)).toNat_lt
    have pos : (AccountView.dataPtr (accPtr p xs 1)+10).toNat =
        (AccountView.dataPtr (accPtr p xs 1)).toNat+10 :=
      u64_add_ofNat_toNat_noWrap (k := 10) (by omega)
    unfold margin dst
    omega

end Program.BankExecCross
