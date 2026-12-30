import BankExecCrossSigned

namespace Program.BankExecPosition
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

abbrev lay (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 1
abbrev pidAt (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) := OwnerPair.program p xs len

structure Shape (xs : List SerializedAccSpec) (pid : Pubkey) (len : Ptr) : Prop where
  start : Start xs len .position
  root : Field xs 1 64 pid
  user : Field xs 2 1698 pid
  position : Field xs 3 157 pid

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) (hash : Registry.Digest) : Prop where
  input : BankExecStart.Runtime s p xs len e keys .position
  digest : Shape xs (receiver s p xs len) len →
    RegisterPosition.agrees hash (row s p xs 1) (row s p xs 3)
  root : ∀ b w t, opened s w p xs len 4 b →
    RegisterExec.save (ip p xs) (dst p xs) b w = .ok () t →
    Field xs 1 64 (receiver s p xs len) →
    let a := row s p xs 1
    Derives e a [Creation.seed "risk_layout",field a 42 4]
      (layoutResult t (lay p xs) (pidAt p xs len))
  user : ∀ b w t u, opened s w p xs len 4 b →
    RegisterExec.save (ip p xs) (dst p xs) b w = .ok () t →
    Register.layout (lay p xs) (pidAt p xs len) t = .ok () u →
    Field xs 2 1698 (receiver s p xs len) →
    let m := row s p xs 2
    Derives e m [Creation.seed "margin",field m 42 32,field m 74 4]
      (userResult u (margin p xs) (pidAt p xs len))
  address : ∀ b w t u v, opened s w p xs len 4 b →
    RegisterExec.save (ip p xs) (dst p xs) b w = .ok () t →
    Register.layout (lay p xs) (pidAt p xs len) t = .ok () u →
    Register.user (margin p xs) (pidAt p xs len) 0 6005 u = .ok () v →
    Field xs 3 157 (receiver s p xs len) →
    Derives e (row s p xs 3)
      (RegisterPositionGuard.isoSeeds (row s p xs 1) (row s p xs 2) (row s p xs 3))
      (isoResult v (margin p xs) (lay p xs) (ip p xs) (pidAt p xs len))

variable {rec : Pubkey}
theorem unique (sh : Shape xs rec len) : BankOriginal.Unique xs := by
  have cnt : xs.length = 6 := sh.start.fits.1
  intro i hi
  have rank : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 := by omega
  rcases rank with rfl|rfl|rfl|rfl|rfl|rfl
  · exact sh.start.roles.payer
  · exact sh.root.original
  · exact sh.user.original
  · exact sh.position.original
  · exact sh.start.roles.dst
  · exact sh.start.roles.sys

variable (h : Context s p xs len e keys hash)
    (pre : Start xs len .position)
    (opn : opened s w p xs len 4 b)
    (saved : RegisterExec.save (ip p xs) (dst p xs) b w = .ok () t)
include h pre opn saved

theorem layoutView (fld : Field xs 1 64 (receiver s p xs len)) :
    RegisterGuard.Layout t (lay p xs) (pidAt p xs len) e (row s p xs 1) := by
  have input := h.input
  have count : xs.length = 6 := pre.fits.1
  obtain ⟨win,level⟩ := window (prepared h.input pre) opn saved
  have off := input.passive 1 (by omega) fld.original fld.owner
  have id := win.id
  rw [input.id] at id
  have sp := input.room
  exact ⟨BankRegMiddle.view input.wire (i := 1) (j := 4) (by omega)
    (by decide) (by decide) win fld.original off,id,BankTable.size.trans fld.width,
    by omega,h.root b w t opn saved fld⟩

theorem marginView (fld : Field xs 1 64 (receiver s p xs len))
    (yes : Register.layout (lay p xs) (pidAt p xs len) t = .ok () u)
    (user : Field xs 2 1698 (receiver s p xs len)) :
    RegisterGuard.User u (margin p xs) (pidAt p xs len) e (row s p xs 2) := by
  have count : xs.length = 6 := pre.fits.1
  have idx : 4 < xs.length := by omega
  obtain ⟨win,level⟩ := window (prepared h.input pre) opn saved
  have f := (RegisterGuard.layout (layoutView h pre opn saved fld)).frame _ yes
  have lev := f.level
  have sp := h.input.room
  exact BankExecStart.user h.input.toBankInput idx (i := 2) (by decide) (by decide)
    (BankRegMiddle.next h.input.wire idx win f) (by omega) user (h.user b w t u opn saved yes user)

end Program.BankExecPosition
