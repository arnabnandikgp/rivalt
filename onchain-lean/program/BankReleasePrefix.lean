import BankReleaseAuthority

namespace Program.BankReleasePrefix
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open GovernCheck BankReleaseWire
variable {e : Governance.Env} {b : ReleaseRoute.Slots}

open BankReleaseTable
variable {a : Accounts}

open BankReleaseAdmission BankReleaseAuthority

structure Profile (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) : Prop where
  wire : BankObserved.Input s p xs len
  selector : Selector s p xs len
  id : BankWire.program s p xs len = e.runtime.clearing
  canonical : BankAlias.Canonical xs keys
  first : BankCashAliases.First xs keys
  passive : BankReleaseShape.Shape xs (receiver s p xs len) → Passive xs
  answers : 7 ≤ xs.length → BankReleaseShape.Shape xs (receiver s p xs len) →
    Answers s (layout p xs len) e (rows s p xs)
  room : 600 ≤ s.stackSp.toNat

def Ready (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) :=
  (7 ≤ xs.length ∧ xs.length ≤ 71) ∧ 16 ≤ len.toNat ∧ BankAlias.Distinct keys xs.length ∧
  BankReleaseShape.Shape xs (receiver s p xs len) ∧
  Authorized e (rows s p xs) ∧ Index (rows s p xs)

variable (c : Profile s p xs len e keys)
include c

theorem authorized (lo : 7 ≤ xs.length) (sh : BankReleaseShape.Shape xs (receiver s p xs len)) :
    Spec s (ReleaseRoute.inspect (layout p xs len) s) 600
      (Authorized e (rows s p xs) ∧ Index (rows s p xs)) :=
  GovernCheck.change (BankReleaseAdmission.checked (images c.wire c.id lo sh (c.passive sh))
    (c.answers lo sh) c.room) spec

theorem necessary (ok : ReleaseSigned.entry p s = .ok () post) : Ready s p xs len e keys := by
  obtain ⟨cnt,wide,unique,sh,_⟩ :=
    BankReleaseFront.accepted c.wire c.selector c.room c.first c.canonical ok
  exact ⟨cnt,wide,unique,sh,(authorized c cnt.1 sh).iff.mp
    (BankReleaseRun.passed c.wire c.selector ok).2⟩

theorem boundary (ready : Ready s p xs len e keys) :
    (∃ t, ReleaseRoute.inspect (layout p xs len) s = .ok () t ∧ Frame s t 600) ∧
    ReleaseSigned.entry p s = ReleaseRoute.execute (layout p xs len)
      (BankReleaseRun.units s p xs len) (UInt64.ofNat xs.length) s := by
  obtain ⟨cnt,wide,unique,sh,auth⟩ := ready
  have h := authorized c cnt.1 sh
  obtain ⟨t,pre⟩ := h.iff.mpr auth
  exact ⟨⟨t,pre,h.frame _ pre⟩,BankReleaseFront.resolved c.wire c.selector c.room
    c.first c.canonical cnt wide unique⟩

theorem refused (no : ¬ Ready s p xs len e keys) :
    (∃ code t, ReleaseSigned.entry p s = .err code t) ∧
      OwnerReceipt.visible s (ReleaseSigned.entry p s) = s := by
  cases op : ReleaseSigned.entry p s with
  | err => exact ⟨⟨_,_,rfl⟩,rfl⟩
  | ok value state =>
    cases value
    exact (no (necessary c op)).elim

end Program.BankReleasePrefix
