import LaneStartBank

namespace Program.LaneStartOutcome
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}
open LaneStartRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open LaneStartPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}

open LaneStartFront (Prepared Full)
open LaneStartServices (Services rent)
open LaneStartScope (Scope retained later together)
open LaneStartWire (identities)
variable (h : Services s p len xs env addr) (many : 14 ≤ xs.length)
    (front : Prepared s p xs len env addr)
    (a : openPos p len xs s = .ok mb t) (b : openLane p len xs t = .ok rb u)
open LaneStartWire (Find)
open LaneStartFinish (Can Terms)
open LaneStartLate (Checks)
open LaneStartStore (Base model ip cap)
open LaneStartScope (Away)
open LaneStartEconomics (Valid)
open LaneStartSaved (Written)
open MakerDynamic (data)
open CreateBank (cost)
variable {find : Find} {n lots : Ptr}
open LaneStartReceipt (Failure Receipt)
open LaneStartPrediction (attempt remainder output)
open LaneStartDecision (Unique Allows)
open LaneStartLedger (slots balances ledger images projected)
open LaneStartTarget (Runtime)
open LaneStartBooks (Bound)
open LaneStartWire (Find)
open LaneStartBank (Input floor settled Matches host)
variable (ctx : Input s p xs len env addr find)

theorem enough {x : LaneStartHost.Receipt} (obs : Matches s post p xs x) :
    floor s post p xs ↔ x.remainder = 0 ∨ ProducerRegistration.rent (runtime s env addr) 0 ≤ x.remainder := by
  rw [floor,obs.2.2.2]
  rfl

theorem actual (x : LaneStartHost.Receipt) (ok : Matches s post p xs x) :
    settled s p xs (.ok () post) = some post ↔
    x.remainder = 0 ∨ ProducerRegistration.rent (runtime s env addr) 0 ≤ x.remainder := by
  rw [← enough ok]
  simp [settled,floor]
  grind

include ctx

theorem attempted {x : LaneStartHost.Receipt} (yes : attempt s p len xs env addr find = some x) :
    ∃ post, LaneStart.entry p s = .ok () post ∧ Matches s post p xs x := by
  have proof := LaneStartBank.complete ctx
  cases hit : LaneStart.entry p s with
  | ok a post =>
    cases a
    obtain ⟨z,eq,obs,_⟩ := LaneStartBank.matched ctx hit
    rw [yes] at eq
    cases eq
    exact ⟨post,rfl,obs⟩
  | err e post =>
    rw [hit,Receipt] at proof
    exact False.elim (proof.1 (LaneStartPrediction.admitted yes).2)

theorem committed {x : LaneStartHost.Receipt} :
    host s p len xs env addr find = some x ↔
    attempt s p len xs env addr find = some x ∧
    ∃ post, LaneStart.entry p s = .ok () post ∧ Matches s post p xs x ∧
      settled s p xs (.ok () post) = some post := by
  rw [host,LaneStartHost.accepted]
  constructor
  · rintro ⟨yes,ok⟩
    obtain ⟨post,hit,obs⟩ := attempted ctx yes
    exact ⟨yes,post,hit,obs,(actual _ obs).mpr ok⟩
  · rintro ⟨yes,_,_,obs,ok⟩
    exact ⟨yes,(actual _ obs).mp ok⟩

theorem refused :
    host s p len xs env addr find = none ↔
    (∃ e post, LaneStart.entry p s = .err e post ∧ Failure s post p xs len e ∧
      OwnerReceipt.visible s (.err e post) = s ∧ attempt s p len xs env addr find = none) ∨
    (∃ post x, LaneStart.entry p s = .ok () post ∧ attempt s p len xs env addr find = some x ∧
      Matches s post p xs x ∧ 0 < x.remainder ∧
      x.remainder < 128*s.rent.lamportsPerByteYear.toNat ∧ x.events.length = 2 ∧
      (settled s p xs (.ok () post)).getD s = s) := by
  have proof := LaneStartBank.complete ctx
  constructor
  · intro no
    cases hit : LaneStart.entry p s with
    | err e post =>
      rw [hit,Receipt] at proof
      exact .inl ⟨e,post,rfl,proof.2.1,rfl,LaneStartPrediction.denied proof.1⟩
    | ok a post =>
      cases a
      obtain ⟨x,yes,obs,count⟩ := LaneStartBank.matched ctx hit
      have neg : ¬floor s post p xs := by
        intro pos
        have ok := (LaneStartBank.committed ctx).mpr ⟨post,hit,pos⟩
        rw [no] at ok
        contradiction
      have dust := mt (enough (env:=env) (addr:=addr) obs).mpr neg
      change ¬(x.remainder = 0 ∨ 128*s.rent.lamportsPerByteYear.toNat ≤ x.remainder) at dust
      simp only [attempt,count,ite_true] at yes
      have events := (LaneStartEffect.attemptedOutputs yes).2.2.2.2.2.1
      refine .inr ⟨post,x,rfl,by simp only [attempt,count,ite_true,yes],obs,by omega,by omega,events,?_⟩
      unfold floor at neg
      simp [settled,neg]
  · rintro (⟨_,_,_,_,_,no⟩|⟨_,x,_,yes,_,pos,low,_⟩)
    · rw [host,no];rfl
    · rw [host,yes]
      exact (LaneStartHost.rollback (rt:=runtime s env addr) pos low).1

theorem conserved (hit : LaneStart.entry p s = .ok () post) :
    (balances post p xs).sum = (balances s p xs).sum ∧
    funds post (position p xs) = cost s 157 ∧ funds post (lane p xs) = cost s 191 ∧
    ∃ events : List Bytes, events.length = 2 ∧ post.logs = (OwnerTriple.logged s events).logs := by
  have proof := LaneStartBank.complete ctx
  rw [hit,Receipt] at proof
  obtain ⟨_,_,_,_,_,_,_,write⟩ := proof
  obtain ⟨x,yes,obs,count⟩ := LaneStartBank.matched ctx hit
  simp only [attempt,count,ite_true] at yes
  have effect := LaneStartEffect.attemptedOutputs yes
  have eq := write.money
  simp only [balances,ledger,List.cons.injEq] at eq
  exact ⟨by rw [obs.2.1];exact effect.2.1.symm,eq.2.2.2.2.2.2.2.1,eq.2.2.2.2.2.2.2.2.1,
    x.events,effect.2.2.2.2.2.1,obs.2.2.1⟩

end Program.LaneStartOutcome
