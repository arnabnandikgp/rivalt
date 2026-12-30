import LaneCashReceipt

namespace Program.LaneCashConservation
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire
open LaneCashPlan
open Governance (Env field asBytes)
open LaneCashMove (Funds)
open Portfolio (Row due settled)
open Venue.Release (leg)
variable {a : Accounts} {e : Env} {xs : List Raw} {p : Plan} {t : Request}
open LaneCashHost (clearing separate room prepare placement attempt commit revert early logs)
open LaneCashEvents (first revision marginRevision laneRevision)
variable {rt : LaneCashHost.Runtime} {msg : Bytes} {c : Venue.Tick.Change}

open LaneCashReceipt (Allowed)
open LaneCashMove (units)
open LaneCashEvents (last membership)
open LaneCashOutcome (updated)

theorem reconciled (ok : Allowed rt a xs msg p c) :
    a.owner.signer = true ∧
    p.position.q = (leg a.position).q ∧ p.position.basis = (leg a.position).basis ∧
    Rivalt.Risk.claim p.position p.price p.index =
      Rivalt.Risk.claim (leg a.position) p.price p.index + (p.credit : Int) ∧
    units p.after + p.credit + p.dust = units (money a) ∧
    (p.credit = 0 → journal p xs = xs ∧ p.after.fraction = (money a).fraction) ∧
    (0 < p.credit → ∃ l pool y,
      p.paid = some ⟨l,pool,y⟩ ∧
      units p.after + y.pool + y.surplus = units (money a) + (funds l pool).pool + (funds l pool).surplus ∧
      LaneEndCredit.total y.ledger = LaneEndCredit.total (funds l pool).ledger) := by
  have step := ok.2.2.2.1
  obtain ⟨qty,basis,_,claim,cash,_⟩ := LaneCashEffects.invariant step
  refine ⟨(LaneCashAccess.authority ok.1).1,qty,basis,claim,cash,?_,?_⟩
  · intro h
    obtain ⟨_,same,_,frac⟩ := LaneCashEffects.unpaid step h
    exact ⟨same,frac⟩
  · intro h
    obtain ⟨_,l,pool,y,_,pair,_,balance,same⟩ := LaneCashEffects.required step h
    exact ⟨l,pool,y,pair,balance,same⟩

theorem counted (ok : Allowed rt a xs msg p c) :
    xs.length ≤ 64 ∧ (xs.map (·.account.key)).Nodup ∧
    (∀ k, k ∈ c.used ++ witnesses p ↔ ∃ r ∈ xs, r.account.key = k) ∧
    revision a < 2^64 ∧ marginRevision a < 2^64 ∧ laneRevision a < 2^64 := by
  obtain ⟨_,apart,_,_,rev,_,_,checked,lane,margin⟩ := ok
  simp only [separate,Bool.and_eq_true,decide_eq_true_eq] at apart
  obtain ⟨unique,exactKeys⟩ := (Cross.exactSet _ _).mp checked
  exact ⟨apart.1.1,unique,exactKeys,rev,margin,lane⟩

theorem events (ok : Allowed rt a xs msg p c) :
    let result := attempt rt a xs msg
    result.rows = roles (updated a p c.location) ++ c.pages ∧ result.committed = true ∧
    logs result = first a p ++ [membership a p c.location] ++ last a p (terms msg) rt.venue.clock.slot ∧
    (logs result).getLast? = some (LaneCashEvents.budget a p rt.venue.clock.slot) ∧
    3 ≤ (logs result).length ∧ (logs result).length ≤ 5 := by
  rw [LaneCashReceipt.accepted ok]
  have order := LaneCashEvents.order a p (terms msg) rt.venue.clock.slot c.location
  refine ⟨rfl,rfl,rfl,order.1,?_⟩
  change 3 ≤ (first a p ++ [membership a p c.location] ++
      last a p (terms msg) rt.venue.clock.slot).length ∧ _ ≤ 5
  simp only [logs,commit,early,ite_true,order.2]
  split <;> split <;> decide

end Program.LaneCashConservation
