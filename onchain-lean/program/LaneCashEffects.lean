import LaneCashSelection

namespace Program.LaneCashEffects
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire
open LaneCashPlan
open Governance (Env field asBytes)
open LaneCashMove (Funds)
open Portfolio (Row due settled)
open Venue.Release (leg)
variable {a : Accounts} {e : Env} {xs : List Raw} {p : Plan} {t : Request}

open LaneCashSelection (decision quote)
open LaneCashMove (units)
open Rivalt.Risk (claim)

theorem invariant (ok : plan e a xs t = some p) :
    p.position.q = (leg a.position).q ∧ p.position.basis = (leg a.position).basis ∧
    (destination p).q = (LaneCashPrior.origin a).q ∧
    claim p.position p.price p.index = claim (leg a.position) p.price p.index + (p.credit : Int) ∧
    units p.after + p.credit + p.dust = units (money a) ∧
    LaneCashHealth.funded p.after.cash p.after.fraction ∧ p.after.free ≤ LaneEndCredit.limit := by
  rcases decision.mp ok with ⟨_,y,h,rfl⟩|⟨_,x,ks,y,pair,snap,h,_,rfl⟩
  · obtain ⟨balance,_,_,_,back,cap⟩ := LaneCashMove.preserved h
    refine ⟨rfl,rfl,rfl,(Int.add_zero _).symm,?_,back,cap⟩
    simpa only [topUp,Nat.add_zero] using balance
  · have l := (quote snap).2.1
    obtain ⟨_,cap,_,_,balance,_⟩ := LaneCashMove.conserved h
    obtain ⟨_,_,_,_,_,_,health,_⟩ := LaneCashMove.outgoing.mp h
    have back := ((LaneCashHealth.eligibility _ _ _ _).mp health).1
    obtain ⟨q,b,_,_,_,nonneg,eq⟩ := Portfolio.settlement x
    have same := q.trans (congrArg Rivalt.Risk.Leg.q l)
    rw [l,← Int.toNat_of_nonneg nonneg] at eq
    exact ⟨same,b.trans (congrArg Rivalt.Risk.Leg.basis l),same,eq,balance,back,cap⟩

theorem required (ok : plan e a xs t = some p) (positive : 0 < p.credit) :
    t.into = false ∧ ∃ l pool y,
      load e a xs = some (l,pool) ∧ p.paid = some ⟨l,pool,y⟩ ∧
      LaneCashBacking.credit (funds l pool) p.credit (money a).fraction = some y ∧
      units p.after + y.pool + y.surplus = units (money a) + (funds l pool).pool + (funds l pool).surplus ∧
      LaneEndCredit.total y.ledger = LaneEndCredit.total (funds l pool).ledger := by
  rcases decision.mp ok with ⟨_,y,h,rfl⟩|⟨dir,x,ks,y,pair,_,h,paid,rfl⟩
  · exact False.elim (Nat.lt_irrefl 0 positive)
  · obtain ⟨l,pool,alloc,witness,change,rfl⟩ := (LaneCashSelection.debt
      (show 0 < (due x).toNat from positive)).mp paid
    obtain ⟨balanced,same,_⟩ := LaneCashBacking.balanced h change
    exact ⟨dir,l,pool,alloc,witness,rfl,change,balanced,same⟩

theorem unpaid (ok : plan e a xs t = some p) (noneDue : p.credit = 0) :
    p.paid = none ∧ journal p xs = xs ∧ p.dust = 0 ∧ p.after.fraction = (money a).fraction := by
  rcases decision.mp ok with ⟨_,y,h,rfl⟩|⟨_,x,ks,y,pair,_,h,paid,rfl⟩
  · exact ⟨rfl,rfl,rfl,(LaneCashMove.preserved h).2.2.2.1⟩
  · change (due x).toNat = 0 at noneDue
    rw [noneDue,LaneCashSelection.zero,Option.some.injEq] at paid
    subst pair
    have frac := (LaneCashMove.conserved h).2.2.2.1
    obtain ⟨used,_,dust⟩ := LaneCashDebt.noRounding (due x).toNat (money a).fraction (by simp [noneDue])
    rw [used,Nat.add_zero] at frac
    exact ⟨rfl,rfl,dust,frac⟩

end Program.LaneCashEffects
