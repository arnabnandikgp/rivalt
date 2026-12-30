import LaneCashClaim
import TickMemberWeight

namespace Program.LaneCashChange
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (asBytes field)
open EventBuffer FundBuffer
open LaneEndEventWord (putWord putByte)
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
variable {s t u : SvmState} {ctx p r m b key prior rev : Ptr}
    {ma pos record : Raw} {xs ys : Bytes} {cap n : Nat} {a : Accounts} {plan : Plan}

open WideMemory (value)
open FundSigned (signed)
open Portfolio (Row settled valid)
open Venue.Release (leg)

theorem split (a b c d : Ptr) :
    (a != c || b != d) = (signed (WideValue.join a b) != signed (WideValue.join c d)) := by
  have eq : signed (WideValue.join a b) = signed (WideValue.join c d) ↔ a = c ∧ b = d := by
    constructor
    · intro same
      have h := congrArg WideDivide.pack same
      rw [FundSigned.valid _ (WideValue.bound ..),FundSigned.valid _ (WideValue.bound ..)] at h
      have lo := a.toNat_lt
      have hi := c.toNat_lt
      unfold WideValue.join at h
      exact ⟨UInt64.toNat_inj.mp (by omega),UInt64.toNat_inj.mp (by omega)⟩
    · rintro ⟨rfl,rfl⟩;rfl
  apply Bool.eq_iff_iff.mpr
  simp only [Bool.or_eq_true,bne_iff_ne,ne_eq,eq]
  grind

def test (s : SvmState) (ctx p : Ptr) :=
  (signed (value s (p+81)) != signed (value s (ctx+160))) ||
  (signed (value s (p+97)) != signed (value s (ctx+176))) ||
  (signed (value s (p+113)) != signed (value s (ctx+192)))

theorem run (s : SvmState) (ctx p : Ptr) :
    LaneCashPool.changed ctx p s = .ok (test s ctx p) s := by
  simp only [test,value,← split,← Bool.or_assoc,UInt64.add_assoc]
  rfl

structure Values (s : SvmState) (ctx p : Ptr) (a : Accounts) (plan : Plan) : Prop where
  c : signed (value s (p+81)) = (leg a.position).checkpoint
  t : signed (value s (p+97)) = (leg a.position).trading
  f : signed (value s (p+113)) = (leg a.position).funding
  checkpoint : signed (value s (ctx+160)) = plan.position.checkpoint
  trading : signed (value s (ctx+176)) = plan.position.trading
  funding : signed (value s (ctx+192)) = plan.position.funding

theorem checked (h : Values s ctx p a plan) (post : LaneCashClaim.Posted plan rev) :
    (rev != 0 || test s ctx p) = LaneCashEvents.changed a plan := by
  have paid : (rev != 0) = plan.paid.isSome := by
    unfold LaneCashClaim.Posted at post
    cases eq : plan.paid <;> rw [eq] at post
    · simp [show rev = 0 from post]
    · obtain ⟨pos,_⟩ := post
      simp [pos]
  rw [paid,test,h.c,h.t,h.f,h.checkpoint,h.trading,h.funding,Bool.or_comm]
  rfl

theorem inputs {x : Row} (ok : valid x)
    (old : BytesAt s p pos.data) (size : pos.data.length = 157)
    (orig : ∀ i : Nat, 81 ≤ i → i ≤ 113 →
      RiskWire.signed pos.data i 16 = RiskWire.signed a.position.data i 16)
    (next : LaneCashCollected.Position s ctx x) (eq : plan.position = settled x) :
    Values s ctx p a plan := by
  have prev (i : Nat) (lo : 81 ≤ i) (hi : i ≤ 113) :=
    (FundSigned.decode old i (by omega)).trans (orig i lo hi)
  obtain ⟨_,tr,fu,cp⟩ := (TickMemberWeight.bounds ok).2
  refine ⟨prev 81 (by decide) (by decide),prev 97 (by decide) (by decide),
    prev 113 (by decide) (by decide),?_,?_,?_⟩
  · rw [eq,next.checkpoint,FundSigned.representable _ (by omega)]
  · rw [eq,next.trading,FundSigned.representable _ (by omega)]
  · rw [eq,next.funding,FundSigned.representable _ (by omega)]

end Program.LaneCashChange
