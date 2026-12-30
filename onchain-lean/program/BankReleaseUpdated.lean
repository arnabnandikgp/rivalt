import BankReleaseOldView

namespace Program.BankReleaseUpdated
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

open BankReleaseWitness
open TickOldCell (saved)
open TickLocationImage (locationBytes)
variable {page : Key}

open BankReleaseLive

open BankReleaseVisit
variable {raw : Raw} {right : Ptr}

open BankReleaseLocation
variable {w' : SvmState}

open BankReleasePrior
open BankReleaseAfter

open BankReleasePrevious
open BankReleaseRun (units)
open BankReleaseOff (Funded Payment)

open BankReleaseAt
open ReleaseRequest (Book Resolved)
variable {acc : Ptr} {y' : SvmState}

open BankReleaseSnapshot
variable {mid dst : SvmState}

open BankReleaseOldView
open ReleaseNext (build loc onPage)
variable {req : Book}

/-- Membership after the payment uses the collected position, retained
fraction and remaining funded collateral. Quantity is unchanged. -/
def Image (z mid : SvmState) (ctx left width : Ptr) (req : Book) :=
  TickMemberImage.Image z mid (ctx+328) left (word req.p 149) width
    (ReleasePayment.credit req.x).position (orders req.p)

theorem built (data : ReleaseNext.Input z b ctx width req)
    (op : build b ctx left width z = .ok () mid) : Image z mid ctx left width req :=
  (TickMemberImage.decision (updated data.data.pos data.data.widthOk data.data.prepared)
    left).2.2.1 mid op

theorem locationOK (h : Resolved req) (data : ReleaseNext.Input z b ctx width req)
    (paid : req.amount n left right) :
    (∃ mid, build b ctx left width z = .ok () mid) ↔
      (onPage req → TickLocate.valid (loc req left width)) := by
  have dec := (TickMemberImage.decision
    (updated data.data.pos data.data.widthOk data.data.prepared) left).2.2.2
  rw [show (∃ mid, build b ctx left width z = .ok () mid) ↔ _ from dec,
    and_iff_right (ReleaseNext.cash h paid),TickMemberImage.LocationOK,TickMemberWeight.member,
    ReleaseNext.fraction h]
  change orders req.p = true ∨ req.x.leg.q = 0 ∨ TickLocate.valid (loc req left width) ↔ _
  unfold onPage
  grind

theorem active (h : Resolved req) (im : Image z mid ctx left width req) (live : onPage req) :
    TickMemberFrame.Frame z mid (ctx+328) 96 ∧
    TickMemberActive.Fields mid (ctx+328) (req.plan left).y ∧
    BytesAt mid (ctx+328) (locationBytes (loc req left width)) := by
  have data := im.2
  have nonzero : (ReleasePayment.credit req.x).position.q ≠ 0 := live.2
  simp only [live.1,Bool.false_eq_true,ite_false,ite_eq_right nonzero,TickMemberWeight.member,
    ReleaseNext.fraction h] at data
  exact data

theorem before (f : TickMemberFrame.Frame z mid (ctx+328) 96)
    (lo : z.stackSp.toNat ≤ ctx.toNat) (hi : ctx.toNat+432 ≤ 0x400000000) :
    Before z mid ctx := by
  have pos : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  have level := f.level
  refine ⟨by omega,?_,?_⟩
  · intro j ge
    change 0x400000000 ≤ j.toNat at ge
    exact f.keep j (by omega) (.inr (by omega))
  · exact fun j ge lt => f.keep j (by omega) (.inl (by omega))

theorem range (h : Resolved req) (data : ReleaseNext.Input z b ctx width req)
    (op : build b ctx left width z = .ok () mid) (live : onPage req) :
    TickLocate.valid (loc req left width) := by
  have ok := ((TickMemberImage.decision
    (updated data.data.pos data.data.widthOk data.data.prepared) left).2.2.2.mp ⟨_,op⟩).2
  rcases ok with pending|flat|valid
  · rw [live.1] at pending;contradiction
  · exact (live.2 flat).elim
  rw [TickMemberWeight.member,ReleaseNext.fraction h] at valid
  exact valid

end Program.BankReleaseUpdated
