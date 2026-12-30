import BankReleaseParent

namespace Program.BankReleaseOff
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

variable {depth : Nat} {tail : List Raw} {visits : List Key} {rec : Ptr}

open BankReleaseCarry

open BankReleaseAfter
open BankReleaseRun (units)
variable {dest right : Ptr} {y' : SvmState}

open Portfolio ReleasePayment

def Funded (a : Accounts) (v : Row) (n left right : Ptr) :=
  0 < n.toNat ∧ (word a.pos 137).toNat ≤ left.toNat ∧
  right.toNat = (word a.margin 83).toNat+n.toNat ∧
  (left.toNat : Int)+right.toNat+(credit v).atoms =
    ((word a.pos 45).toNat : Int)+(word a.margin 83).toNat ∧
  (credit v).atoms*unit = (credit v).pool+(credit v).dust ∧
  0 ≤ (credit v).dust ∧ (credit v).dust < unit ∧
  n.toNat ≤ capacity (word a.pos 45).toNat (word a.pos 137).toNat [v]

def Payment (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (v : Row) (left right : Ptr) :=
  let a := rows s p xs
  ReleaseBalance.payment a.pos a.margin (units s p xs len) v = some ⟨left,right,credit v⟩

variable (h : BankReleaseGuard.Service s p xs len e keys addr)
include h

theorem entry (load : BankReleaseRow.Loaded s p xs e addr v) (off : ¬ Active (rows s p xs) v) :
    ReleaseSigned.entry p s = .ok () post ↔
      Ready s p xs len e keys ∧ Allowed (rows s p xs) v ∧
      ∃ ctx t u z left right y,
        Prepared s t u p xs len ctx e addr v ∧ old p xs ctx u = .ok () z ∧
        Payment s p xs len v left right ∧
        ReleaseBalance.after (layout p xs len) ctx left z = .ok () y ∧
        ReleaseRoute.tail (layout p xs len) ctx (units s p xs len) left right y = .ok () post := by
  constructor
  · intro ok
    obtain ⟨ready,w,found,allowed⟩ := BankReleaseGuard.necessary h ok
    have eq := BankReleaseGuard.one load found
    subst w
    obtain ⟨ctx,t,u,z,prep,_,_,_,prior⟩ := BankReleaseGuard.reach h ready load allowed
    obtain ⟨l,r,y,paid,next,last⟩ :=
      (BankReleaseParent.decision h ready prep off (prior off)).mp ok
    exact ⟨ready,allowed,ctx,t,u,z,l,r,y,prep,prior off,paid,next,last⟩
  · rintro ⟨ready,_,_,_,_,_,l,r,y,prep,op,paid,next,last⟩
    exact (BankReleaseParent.decision h ready prep off op).mpr ⟨l,r,y,paid,next,last⟩

theorem funded (load : BankReleaseRow.Loaded s p xs e addr v) (off : ¬ Active (rows s p xs) v)
    (ok : ReleaseSigned.entry p s = .ok () post) :
    ∃ left right ctx y, Payment s p xs len v left right ∧
      Funded (rows s p xs) v (units s p xs len) left right ∧
      ReleaseRoute.tail (layout p xs len) ctx (units s p xs len) left right y = .ok () post := by
  obtain ⟨_,_,ctx,_,_,_,l,r,y,_,_,paid,_,last⟩ := (entry h load off).mp ok
  exact ⟨l,r,ctx,y,paid,Venue.Release.releaseFunded paid,last⟩

theorem refused (load : BankReleaseRow.Loaded s p xs e addr v) (off : ¬ Active (rows s p xs) v)
    (bad : ¬ ∃ l r, Payment s p xs len v l r) :
    (∃ code t, ReleaseSigned.entry p s = .err code t) ∧
      OwnerReceipt.visible s (ReleaseSigned.entry p s) = s := by
  cases op : ReleaseSigned.entry p s with
  | err => exact ⟨⟨_,_,rfl⟩,rfl⟩
  | ok value state =>
    cases value
    obtain ⟨l,r,_,_,paid,_⟩ := funded h load off op
    exact (bad ⟨l,r,paid⟩).elim

end Program.BankReleaseOff
