import BankExecWindow

namespace Program.BankExecStart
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

/- These hypotheses are local to the serialized bank. In particular
the key used for a lookup is read from a real original slot. -/
structure BankInput (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) (op : Op) : Prop where
  wire : BankObserved.Input s p xs len
  selector : Selector s p xs len op
  id : program s p xs len = e.runtime.clearing
  canonical : BankAlias.Canonical xs keys
  room : 816 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  passive : ∀ i, i < xs.length → (descriptor xs i).isDup = false →
    (descriptor xs i).owner = receiver s p xs len → (descriptor xs i).isExecutable = 0

structure Start (xs : List SerializedAccSpec) (len : Ptr) (op : Op) : Prop where
  fits : Fits xs len op
  roles : BankRegFresh.Slots xs op
  zero : (descriptor xs (dest op)).lamports = 0

def CreationService (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (j : Nat) :=
  BankRegSearch.Service s (RegisterExec.args s (accPtr p xs (j-1)))
    (accPtr p xs 0) (accPtr p xs j) (accPtr p xs (j+1)) (OwnerPair.program p xs len)
    (RegisterExec.buf s) 2 124 e (row s p xs 0) (row s p xs j) (row s p xs (j+1))
    (RegisterExec.seeds (row s p xs (j-1)))

structure Runtime (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) (op : Op) : Prop extends BankInput s p xs len e keys op where
  systemFrame : Start xs len op → ∀ b w, opened s w p xs len (dest op) b →
    Call s w (accPtr p xs 0) (accPtr p xs (dest op)) 124 ∧
    w.stackSp.toNat+416 = s.stackSp.toNat ∧
    BytesAt w (AccountView.dataPtr (accPtr p xs (dest op))) (Creation.zeros 124)
  create : Start xs len op → BankOriginal.Unique xs → CreationService s p xs len e (dest op)

variable (input : BankInput s p xs len e keys op)

include input in
theorem start (ok : RegisterWire.entry p s = .ok () t) : Start xs len op := by
  obtain ⟨fits,roles,zero,_⟩ := BankRegFresh.required input.wire input.selector ok
  exact ⟨fits,roles,zero⟩

theorem fresh (wire : BankObserved.Input s p xs len) (shape : Start xs len op) :
    CreateFresh.Linked s (accPtr p xs 0) (accPtr p xs (dest op)) (accPtr p xs (system op))
      (row s p xs 0) (row s p xs (dest op)) (row s p xs (system op)) 0 := by
  have view := BankRegFresh.linked wire shape.fits shape.roles
  rw [shape.zero] at view
  exact view

theorem user (h : BankInput s p xs len e keys op)
    (idx : j < xs.length) (inside : 0 < i) (lt : i < j)
    (win : Window s w p xs len j) (room : 104 ≤ w.stackSp.toNat)
    (field : Field xs i 1698 (receiver s p xs len))
    (addr : let a := row s p xs i
            Derives e a [Creation.seed "margin",Governance.field a 42 32,Governance.field a 74 4]
              (userResult w (accPtr p xs i) (OwnerPair.program p xs len))) :
    RegisterGuard.User w (accPtr p xs i) (OwnerPair.program p xs len) e (row s p xs i) := by
  have off := h.passive i (Nat.lt_trans lt idx) field.original field.owner
  have id := win.id
  rw [h.id] at id
  exact ⟨BankRegMiddle.view h.wire idx inside lt win field.original off,id,
    BankTable.size.trans field.width,room,addr⟩

theorem layout (tab : Table s p xs len) (idx : j < xs.length)
    (low : w.stackSp.toNat ≤ s.stackSp.toNat) :
    RegisterFrame.Layout w (accPtr p xs 0) (accPtr p xs j) :=
  ⟨Nat.le_trans low (pay tab (i := 0) (by omega)),Nat.le_trans low (pay tab idx),
    BankSetupSpace.before tab (Nat.zero_le _) idx,BankSetupSpace.before tab (Nat.le_refl _) idx⟩

variable (h : Runtime s p xs len e keys op) (sh : Start xs len op)
include h sh

theorem prepared : Prefix s p xs len (dest op) :=
  ⟨h.wire,(BankRegFresh.indices sh.fits).2.1,by cases op <;> decide,
    sh.roles.payer,sh.roles.dst,h.systemFrame sh⟩

theorem mapping (uniq : BankOriginal.Unique xs) :
    CreateSingle.Mapping s (RegisterExec.args s (accPtr p xs (dest op-1)))
      (accPtr p xs 0) (accPtr p xs (dest op)) (accPtr p xs (system op))
      (OwnerPair.program p xs len) (RegisterExec.buf s) 2 124 e
      (row s p xs 0) (row s p xs (dest op)) (row s p xs (system op))
      (RegisterExec.seeds (row s p xs (dest op-1))) := by
  have svc := h.create sh uniq
  unfold CreationService at svc
  rw [show dest op+1 = system op by cases op <;> rfl] at svc
  exact BankRegSearch.mapping h.wire (fresh h.wire sh) svc (BankObserved.initial s) rfl
    (BankRegSearch.execution (by have := h.room;omega) _) (by decide)

end Program.BankExecStart
