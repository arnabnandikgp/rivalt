import ProducerStage

namespace Program.ProducerRent
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open ProducerSeeds
open ProducerStage (Asked Tried)
open CreateBank (Allocated cost funds)
open ProducerRegistration (marginSeeds registrationSeeds)
open FirmEnrollOpen (runtime)
variable {s t u v : SvmState} {o m r y pid msg : Ptr}
    {owner cap reg sys : Raw} {env : Governance.Env} {addr : List Bytes → Option Key}
    {mf rf : UInt64} {mb rb : UInt8} {ix : Bytes}

abbrev firstStage (s : SvmState) (o m y pid msg : Ptr) (env : Governance.Env)
    (owner cap sys : Raw) (mf : UInt64) (ix : Bytes) :=
  ProducerStage.Context s (CreateMargin.args s o msg) o m y pid 3 1698 (first o msg)
    env owner cap sys mf (marginSeeds owner ix)

abbrev nextStage (t : SvmState) (o r y pid msg : Ptr) (env : Governance.Env)
    (owner reg sys : Raw) (rf : UInt64) (ix : Bytes) :=
  ProducerStage.Context t (regArgs t msg) o r y pid 2 215 (second msg)
    env owner reg sys rf (registrationSeeds ix)

structure Context (s : SvmState) (o m r y pid msg : Ptr) (env : Governance.Env)
    (owner cap reg sys : Raw) (mf rf : UInt64) (ix : Bytes) : Prop where
  initial : firstStage s o m y pid msg env owner cap sys mf ix
  next : ∀ t k, ProducerEnroll.newMargin o m y pid msg s = .ok k t →
    nextStage t o r y pid msg env owner reg sys rf ix
  schedule : ∀ t k, ProducerEnroll.newMargin o m y pid msg s = .ok k t → t.rent = s.rent

def Open (s u : SvmState) (o m r y pid msg : Ptr) (mb rb : UInt8) :=
  ∃ t, ProducerEnroll.newMargin o m y pid msg s = .ok mb t ∧
    ProducerEnroll.newRegistration o r y pid msg t = .ok rb u

def Request (s : SvmState) (o : Ptr) (env : Governance.Env)
    (owner cap reg sys : Raw) (mf rf : UInt64) (ix : Bytes) (mb rb : UInt8) :=
  Asked env owner cap sys mf (marginSeeds owner ix) mb ∧ cost s 1698 ≤ funds s o ∧
    Asked env owner reg sys rf (registrationSeeds ix) rb

theorem price (s : SvmState) (env : Governance.Env) (addr : List Bytes → Option Key) (n : Ptr) :
    cost s n = ProducerRegistration.rent (runtime s env addr) n.toNat := by
  rw [MakerInitFunds.charge s env]
  rfl

variable (h : Context s o m r y pid msg env owner cap reg sys mf rf ix)
include h

theorem charge (a : ProducerEnroll.newMargin o m y pid msg s = .ok mb t) :
    (Asked env owner cap sys mf (marginSeeds owner ix) mb ∧ cost s 1698 ≤ funds s o) ∧
      Allocated t o m pid 1698 owner.account.key env.runtime.clearing (funds s o) (cost s 1698) := by
  rw [firstPay] at a
  exact ProducerStage.allocated h.initial a

theorem chargeBoth (a : ProducerEnroll.newMargin o m y pid msg s = .ok mb t)
    (b : ProducerEnroll.newRegistration o r y pid msg t = .ok rb u) :
    (Request s o env owner cap reg sys mf rf ix mb rb ∧ cost s 1698 + cost s 215 ≤ funds s o) ∧
      Allocated u o r pid 215 owner.account.key env.runtime.clearing (funds s o - cost s 1698)
        (cost s 215) := by
  obtain ⟨⟨asked,room⟩,alloc⟩ := charge h a
  rw [secondPay] at b
  obtain ⟨⟨next,cash⟩,paid⟩ := ProducerStage.allocated (h.next _ _ a) b
  have priceEq : cost t 215 = cost s 215 := by unfold cost;rw [h.schedule _ _ a]
  rw [priceEq,alloc.debit] at paid cash
  exact ⟨⟨⟨asked,room,next⟩,by omega⟩,paid⟩

theorem openBoth : (∃ u, Open s u o m r y pid msg mb rb) ↔
    Request s o env owner cap reg sys mf rf ix mb rb ∧ cost s 1698 + cost s 215 ≤ funds s o := by
  constructor
  · rintro ⟨u,t,a,b⟩
    exact (chargeBoth h a b).1
  · rintro ⟨⟨asked,room,next⟩,total⟩
    obtain ⟨t,a⟩ := (ProducerStage.admissible h.initial).mpr ⟨asked,room⟩
    rw [← firstPay] at a
    have paid := (charge h a).2
    have priceEq : cost t 215 = cost s 215 := by unfold cost;rw [h.schedule _ _ a]
    have cash : cost t 215 ≤ funds t o := by rw [priceEq,paid.debit];omega
    obtain ⟨u,b⟩ := (ProducerStage.admissible (h.next _ _ a)).mpr ⟨next,cash⟩
    exact ⟨u,t,a,by rw [secondPay]; exact b⟩

theorem triedBoth : (∃ t, ProducerEnroll.newMargin o m y pid msg s = .ok mb t ∧
    Tried t (regArgs t msg) o r y pid 2 215 reg) ↔
    ∃ k, Request s o env owner cap reg sys mf rf ix mb k := by
  constructor
  · rintro ⟨t,a,b⟩
    obtain ⟨asked,room⟩ := (charge h a).1
    obtain ⟨k,next⟩ := (ProducerStage.reached (h.next _ _ a)).mp b
    exact ⟨k,asked,room,next⟩
  · rintro ⟨k,asked,room,next⟩
    obtain ⟨t,a⟩ := (ProducerStage.admissible h.initial).mpr ⟨asked,room⟩
    rw [← firstPay] at a
    exact ⟨t,a,(ProducerStage.reached (h.next _ _ a)).mpr ⟨k,next⟩⟩

end Program.ProducerRent
