import BankSampleHistory

namespace Program.BankSamplePair
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundSampleAdmission FundSampleRoute
open GovernInput GovernLookup BankObserved BankOriginal OwnerScratch GovernCheck
variable {s t u v : SvmState} {p q len pid mp fp xp : Ptr} {xs ys : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {post : Raw} {log : Bytes}
open BankSampleForm
open BankSampleRuntime
open BankSampleLink
open BankSampleDecision BankTrace BankAdminAttempt
open FundSampleData FundSampleHost FundingWire
variable {x : Raw} {ix : Bytes} {now seq : UInt64} {price : Epoch.Quotient} {y : Int × Nat}
open BankSampleProgress
open BankSampleHistory
variable {e' : Env} {keys' : Nat → Key} {size : Ptr}

/- Only accumulator data passes between calls. Other accounts, addresses,
signatures, clocks and public inputs can be supplied afresh. -/
structure Advances (s u : SvmState) (p q : Ptr) (xs ys : List SerializedAccSpec) (e e' : Env) : Prop where
  sequence : (expected u q ys).toNat = (expected s p xs).toNat + 1
  acceptance : e.clock.time < e'.clock.time
  slot : read (message s p xs 168) 24 8 < read (message u q ys 168) 24 8
  observation : RiskWire.signed (message s p xs 168) 32 8 < RiskWire.signed (message u q ys 168) 32 8

variable (h : Sampler s p xs len e keys) (cfg : Configured s p xs len) (n : xs.length = 8)
    (ok : Fund.entry p s = .ok () t) (later : Sampler u q ys size e' keys')
    (bound : Configured u q ys size) (count : ys.length = 8)
    (handoff : (row u q ys 7).data = (row t p xs 7).data)
include h cfg n ok later bound count handoff

theorem advances (second : Fund.entry q u = .ok () v) : Advances s u p q xs ys e e' := by
  have first := progress h cfg n ok
  obtain ⟨slot,time,digest⟩ := BankSampleHistory.observed h cfg n ok
  have next := progress later bound count second
  obtain ⟨sel,_,out,event,rule,_⟩ := BankSampleDecision.accepted later bound count second
  have fixed := sel.1
  subst size
  obtain ⟨_,_,terms,price,y,seq,plan,_⟩ :=
    (FundSampleHost.host e' _ _ _ _ _ _ _ _ _ later.now _ _).mp rule.2.2.2
  have step : word (row u q ys 7) 50 = word (row t p xs 7) 50 := by rw [word,word,handoff]
  have ordered : read (row u q ys 7).data 118 32 = 0 ∨ Later (row u q ys 7) (message u q ys 168) :=
    (history terms).2
  rw [handoff] at ordered
  have seen := ordered.resolve_left digest
  unfold Later int at seen
  rw [handoff,slot] at seen
  unfold int at time
  rw [time] at seen
  refine ⟨by rw [next.requested,step,first.advanced],?_,seen.1,seen.2⟩
  have gate : word (row u q ys 7) 50 = 0 ∨ int (row u q ys 7) 58 8 < e'.clock.time :=
    plan.2.1.2
  rw [step] at gate
  rcases gate with zero|newer
  · have inc := first.advanced
    rw [zero,UInt64.toNat_zero] at inc
    omega
  · unfold int at newer
    rw [handoff] at newer
    rw [← first.accepted]
    exact newer

theorem refusal (notLater : ¬ Advances s u p q xs ys e e') :
    ∃ code scratch, Fund.entry q u = .err code scratch ∧ OwnerReceipt.visible u (Fund.entry q u) = u :=
  BankShape.rollback (fun ⟨_,second⟩ => notLater (advances h cfg n ok later bound count handoff second))

end Program.BankSamplePair
