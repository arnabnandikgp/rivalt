import LaneStartSeeds
import ProducerRent

namespace Program.LaneStartRent
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneStartSeeds
open ProducerStage (Asked Tried)
open CreateBank (Allocated cost funds)
open LaneStartWire (positionSeeds laneSeeds)
open FirmEnrollOpen (runtime)
variable {s t u v : SvmState} {o m r y pid ma rg market : Ptr}
    {owner pos lane sys : Raw} {env : Governance.Env} {addr : List Bytes → Option Key}
    {mf rf : UInt64} {mb rb : UInt8} {root listed ident : Raw}

abbrev firstStage (s : SvmState) (o m y pid ma market : Ptr) (env : Governance.Env)
    (owner pos sys : Raw) (mf : UInt64) (root listed : Raw) :=
  ProducerStage.Context s (posArgs s ma market) o m y pid 4 157 (first ma market)
    env owner pos sys mf (positionSeeds root listed)

abbrev nextStage (t : SvmState) (o r y pid rg market : Ptr) (env : Governance.Env)
    (owner lane sys : Raw) (rf : UInt64) (listed ident : Raw) :=
  ProducerStage.Context t (laneArgs t rg market) o r y pid 4 191 (second rg market)
    env owner lane sys rf (laneSeeds ident listed)

structure Context (s : SvmState) (o m r y pid ma rg market : Ptr) (env : Governance.Env)
    (owner pos lane sys : Raw) (mf rf : UInt64) (root listed ident : Raw) : Prop where
  initial : firstStage s o m y pid ma market env owner pos sys mf root listed
  next : ∀ t k, LaneStartAccess.newPosition o m y pid ma market s = .ok k t →
    nextStage t o r y pid rg market env owner lane sys rf listed ident
  schedule : ∀ t k, LaneStartAccess.newPosition o m y pid ma market s = .ok k t → t.rent = s.rent

def Open (s u : SvmState) (o m r y pid ma rg market : Ptr) (mb rb : UInt8) :=
  ∃ t, LaneStartAccess.newPosition o m y pid ma market s = .ok mb t ∧
    LaneStartAccess.newLane o r y pid rg market t = .ok rb u

def Request (s : SvmState) (o : Ptr) (env : Governance.Env)
    (owner pos lane sys : Raw) (mf rf : UInt64) (root listed ident : Raw) (mb rb : UInt8) :=
  Asked env owner pos sys mf (positionSeeds root listed) mb ∧ cost s 157 ≤ funds s o ∧
    Asked env owner lane sys rf (laneSeeds ident listed) rb

variable (h : Context s o m r y pid ma rg market env owner pos lane sys mf rf root listed ident)
include h

theorem charge (a : LaneStartAccess.newPosition o m y pid ma market s = .ok mb t) :
    (Asked env owner pos sys mf (positionSeeds root listed) mb ∧ cost s 157 ≤ funds s o) ∧
      Allocated t o m pid 157 owner.account.key env.runtime.clearing (funds s o) (cost s 157) := by
  rw [firstPay] at a
  exact ProducerStage.allocated h.initial a

theorem chargeBoth (a : LaneStartAccess.newPosition o m y pid ma market s = .ok mb t)
    (b : LaneStartAccess.newLane o r y pid rg market t = .ok rb u) :
    (Request s o env owner pos lane sys mf rf root listed ident mb rb ∧ cost s 157 + cost s 191 ≤ funds s o) ∧
      Allocated u o r pid 191 owner.account.key env.runtime.clearing (funds s o - cost s 157)
        (cost s 191) := by
  obtain ⟨⟨asked,room⟩,alloc⟩ := charge h a
  rw [secondPay] at b
  obtain ⟨⟨next,cash⟩,paid⟩ := ProducerStage.allocated (h.next _ _ a) b
  have priceEq : cost t 191 = cost s 191 := by unfold cost;rw [h.schedule _ _ a]
  rw [priceEq,alloc.debit] at paid cash
  exact ⟨⟨⟨asked,room,next⟩,by omega⟩,paid⟩

theorem openBoth : (∃ u, Open s u o m r y pid ma rg market mb rb) ↔
    Request s o env owner pos lane sys mf rf root listed ident mb rb ∧ cost s 157 + cost s 191 ≤ funds s o := by
  constructor
  · rintro ⟨u,t,a,b⟩
    exact (chargeBoth h a b).1
  · rintro ⟨⟨asked,room,next⟩,total⟩
    obtain ⟨t,a⟩ := (ProducerStage.admissible h.initial).mpr ⟨asked,room⟩
    rw [← firstPay] at a
    have paid := (charge h a).2
    have priceEq : cost t 191 = cost s 191 := by unfold cost;rw [h.schedule _ _ a]
    have cash : cost t 191 ≤ funds t o := by rw [priceEq,paid.debit];omega
    obtain ⟨u,b⟩ := (ProducerStage.admissible (h.next _ _ a)).mpr ⟨next,cash⟩
    exact ⟨u,t,a,by rw [secondPay]; exact b⟩

theorem triedBoth : (∃ t, LaneStartAccess.newPosition o m y pid ma market s = .ok mb t ∧
    Tried t (laneArgs t rg market) o r y pid 4 191 lane) ↔
    ∃ k, Request s o env owner pos lane sys mf rf root listed ident mb k := by
  constructor
  · rintro ⟨t,a,b⟩
    obtain ⟨asked,room⟩ := (charge h a).1
    obtain ⟨k,next⟩ := (ProducerStage.reached (h.next _ _ a)).mp b
    exact ⟨k,asked,room,next⟩
  · rintro ⟨k,asked,room,next⟩
    obtain ⟨t,a⟩ := (ProducerStage.admissible h.initial).mpr ⟨asked,room⟩
    rw [← firstPay] at a
    exact ⟨t,a,(ProducerStage.reached (h.next _ _ a)).mpr ⟨k,next⟩⟩

end Program.LaneStartRent
