import BankResidualArea

namespace Program.BankResidualInput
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
open BankRegWrite BankSetupLedger BankExecStart
variable {events : List Bytes} {out : Raw}
open RegisterResidualRoute (domainPtr margin dst payer)
open BankResidualArea

structure Shape (xs : List SerializedAccSpec) (pid : Pubkey) (len : Ptr) : Prop where
  start : Start xs len .residual
  domain : Field xs 1 82 pid
  user : Field xs 2 1698 pid

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : Prop where
  input : BankInput s p xs len e keys .residual
  domain : Field xs 1 82 (receiver s p xs len) →
    let a := row s p xs 1
    Derives e a [[100,111,109,97,105,110],field a 10 2]
      (GovernLookup.domainResult s (domainPtr p xs) (pidAt p xs len))
  frame : Start xs len .residual → ∀ t b w, beginAt p xs len s = .ok () t →
    RegisterResidualEntry.Open s t w p xs b len →
    Call s w (payer p xs) (dst p xs) 100 ∧ w.stackSp.toNat+520 = s.stackSp.toNat
  creation : Shape xs (receiver s p xs len) len → ∀ t, beginAt p xs len s = .ok () t →
    BankRegSearch.Service s (RegisterResidualRoute.args t (domainPtr p xs) (margin p xs))
      (payer p xs) (dst p xs) (accPtr p xs 4) (pidAt p xs len) (RegisterResidualRoute.buf t)
      4 100 e (row s p xs 0) (row s p xs 3) (row s p xs 4)
      (RegisterResidual.seeds (row s p xs 1) (row s p xs 2))
  address : Shape xs (receiver s p xs len) len → ∀ t b w, beginAt p xs len s = .ok () t →
    RegisterResidualEntry.Open s t w p xs b len →
    let m := row s p xs 2
    Derives e m [Creation.seed "margin",field m 42 32,field m 74 4]
      (userResult w (margin p xs) (pidAt p xs len))

variable {rec : Pubkey}
theorem unique (sh : Shape xs rec len) : BankOriginal.Unique xs := by
  have cnt : xs.length = 5 := sh.start.fits.1
  intro i hi
  have rank : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 := by omega
  rcases rank with rfl|rfl|rfl|rfl|rfl
  · exact sh.start.roles.payer
  · exact sh.domain.original
  · exact sh.user.original
  · exact sh.start.roles.dst
  · exact sh.start.roles.sys

variable (h : Context s p xs len e keys)
include h

theorem window (pre : Start xs len .residual)
    (yes : beginAt p xs len s = .ok () t)
    (opn : RegisterResidualEntry.Open s t w p xs b len) :
    Window s w p xs len 3 ∧ w.stackSp.toNat+520 = s.stackSp.toNat := by
  have count : xs.length = 5 := pre.fits.1
  obtain ⟨call,level⟩ := h.frame pre t b w yes opn
  exact ⟨BankRegWindow.afterCall h.input.wire (j := 3) (by omega) (by decide)
    pre.roles.payer pre.roles.dst (n := 100) (by decide) call.stack call.keep,level⟩

theorem required (ok : RegisterWire.entry p s = .ok () post) :
    Shape xs (receiver s p xs len) len := by
  have pre := start h.input ok
  have count : xs.length = 5 := pre.fits.1
  have input := fresh h.input.wire pre
  rw [route h.input.wire h.input.selector pre.fits] at ok
  simp only [body] at ok
  obtain ⟨t,b,w,u,auth,op,check,_⟩ :=
    (RegisterResidualRoute.run input (domainPtr p xs) (margin p xs) _).mp ok
  have dom := BankDescriptor.passed h.input.wire (i := 1) (by omega)
    (BankObserved.initial s) (BankResidualArea.before auth).1
  have win := (window h pre auth op).1
  rw [RegisterResidual.guards,bind_ok_iff,OwnerContext.one] at check
  obtain ⟨_,user,_⟩ := check
  exact ⟨pre,dom,fieldAt h.input.wire (j := 3) (i := 2) (by omega)
    (by decide) (by decide) win (readUser user)⟩

end Program.BankResidualInput
