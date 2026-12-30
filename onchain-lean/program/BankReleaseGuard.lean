import BankReleaseClass

namespace Program.BankReleaseGuard
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseBoot BankReleaseSite
open BankReleasePrepare TickMemberRead
variable {ctx width n : Ptr} {e : Governance.Env} {addr : RiskWire.Keys}
    {v : Portfolio.Row} {a : Accounts} {b : ReleaseRoute.Slots} {z : SvmState}

open BankReleaseMember TickMemberTag

open BankReleaseClass
open scoped Classical
variable {left : Ptr}

theorem before (run : proceed (layout p xs len) ctx n u = .ok () post) :
    ∃ z, old p xs ctx u = .ok () z := by
  rw [proceed,bind_ok_iff] at run
  obtain ⟨_,_,done,_⟩ := run
  rw [finish,bind_ok_iff,OwnerContext.one] at done
  obtain ⟨z,ok,_⟩ := done
  exact ⟨z,ok⟩

structure Service (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys) : Prop
    extends Market s p xs len e keys addr where
  roomMember : 1432 ≤ s.stackSp.toNat
  width : Ready s p xs len e keys → ValidWidth (rows s p xs)

def Prior (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys) :=
  Ready s p xs len e keys ∧ ∃ v, BankReleaseRow.Loaded s p xs e addr v ∧
    Allowed (rows s p xs) v

theorem one {w : Portfolio.Row} (first : BankReleaseRow.Loaded s p xs e addr v)
    (second : BankReleaseRow.Loaded s p xs e addr w) : v = w :=
  Option.some.inj (first.1.symm.trans second.1)

variable (h : Service s p xs len e keys addr)
include h

theorem necessary (ok : ReleaseSigned.entry p s = .ok () post) : Prior s p xs len e keys addr := by
  have valid := BankReleasePrepare.accepted h.toMarket ok
  obtain ⟨ctx,t,u,v,prep⟩ := priced h.toMarket valid
  have input := BankReleaseMember.checked h.toMarket valid.1 prep h.roomMember (h.width valid.1)
  rw [prep.remaining] at ok
  obtain ⟨_,step⟩ := before ok
  exact ⟨valid.1,v,prep.loaded,((BankReleaseClass.prior input).mp step).1⟩

theorem refused (bad : ¬ Prior s p xs len e keys addr) :
    (∃ code t, ReleaseSigned.entry p s = .err code t) ∧
      OwnerReceipt.visible s (ReleaseSigned.entry p s) = s := by
  cases op : ReleaseSigned.entry p s with
  | err => exact ⟨⟨_,_,rfl⟩,rfl⟩
  | ok value state =>
    cases value
    exact (bad (necessary h op)).elim

theorem reach (ready : Ready s p xs len e keys) (load : BankReleaseRow.Loaded s p xs e addr v)
    (allowed : Allowed (rows s p xs) v) :
    ∃ ctx t u z, Prepared s t u p xs len ctx e addr v ∧
      Member u p xs ctx (rows s p xs) v ∧ make p xs ctx (rows s p xs) u = .ok () z ∧
      BankReleaseClass.Image u z ctx (rows s p xs) v ∧
      (¬ Active (rows s p xs) v → old p xs ctx u = .ok () z) := by
  obtain ⟨ctx,t,u,w,prep⟩ := priced h.toMarket ⟨ready,v,load⟩
  have same := one load prep.loaded
  subst w
  have input := BankReleaseMember.checked h.toMarket ready prep h.roomMember (h.width ready)
  have spec := (TickMemberImage.decision (original input.inputs.pos input.inputs.widthOk)
    (word (rows s p xs).pos 45)).2.2.2
  obtain ⟨z,op⟩ := spec.mpr ⟨(funded input).mpr allowed.1,allowed.2.1⟩
  have image := built input op
  exact ⟨ctx,t,u,z,prep,input,op,image,fun off => (BankReleaseClass.prior input).mpr
    ⟨allowed,z,op,image,by rw [dite_eq_right off]⟩⟩

end Program.BankReleaseGuard
