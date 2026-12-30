import LaneStartDecision

namespace Program.LaneStartRun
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
open LaneStartDecision (requests requested Plan Allows fees Unique)
open LaneStartLedger (slots balances ledger images projected)
open LaneStartTarget (Runtime)
open LaneStartBooks (Bound)
variable (rt : Runtime s p len xs env addr find) (tag : Select s p len xs)
    (unique : Unique s p xs)

def Pass (s t u v : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (mb rb : UInt8) :=
  gate p len xs s = .ok () s ∧ openPos p len xs s = .ok mb t ∧
    openLane p len xs t = .ok rb u ∧ late p len xs u = .ok () v ∧
    GovernProof.Success (complete p xs mb rb v)

def Posted (s post : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (env : Governance.Env) (addr : List Bytes → Option Key) (find : Find) :=
  ∃ mb rb n lots, Plan s p xs len env addr find mb rb ∧ Terms s p len xs n lots ∧
    Valid (row s p xs 4) (row s p xs 6) n lots ∧
    LaneStartLedger.Receipt s post p xs (runtime s env addr) mb rb n lots

include many rt tag unique

theorem plan : Plan s p xs len env addr find mb rb ↔ ∃ t u v, Pass s t u v p xs len mb rb := by
  have h := rt.services
  have gateRule := LaneStartFront.checked (addr:=addr) h.initial many tag s
  constructor
  · rintro ⟨req,fits,tests,can⟩
    obtain ⟨full,alloc⟩ := (requested h many unique).mp req
    have ready := (LaneStartFront.full.mp full).1
    obtain ⟨u,t,a,b⟩ := (LaneStartRent.openBoth (rent h many ready)).mpr ⟨alloc,fits⟩
    obtain ⟨v,ok⟩ := (LaneStartLate.spec h many ready a b (rt.authority _ _ _ _ ready a b)).iff.mpr tests
    exact ⟨t,u,v,gateRule.mpr ⟨ready,rfl⟩,a,b,ok,(LaneStartTarget.allowed many ready a b rt ok).mpr can⟩
  · rintro ⟨t,u,v,gate,a,b,ok,done⟩
    have ready := (gateRule.mp gate).1
    obtain ⟨alloc,fits⟩ := (LaneStartRent.chargeBoth (rent h many ready) a b).1
    exact ⟨(requested h many unique).mpr ⟨LaneStartAfter.full h many ready a,alloc⟩,fits,
      (LaneStartTarget.lateResult many ready a b rt ok).1,(LaneStartTarget.allowed many ready a b rt ok).mp done⟩

theorem posted (hit : LaneStart.entry p s = .ok () post) : Posted s post p len xs env addr find := by
  have h := rt.services
  rw [dispatch h.initial.tab.wire h.initial.tab.below many tag] at hit
  simp only [LaneStartRoute.run,bind_ok_iff,OwnerContext.one] at hit
  obtain ⟨x,gate,mb,t,a,rb,u,b,v,ok,done⟩ := hit
  obtain ⟨ready,rfl⟩ := (LaneStartFront.checked (addr:=addr) h.initial many tag _).mp gate
  have allow := (plan (mb:=mb) (rb:=rb) many rt tag unique).mpr ⟨t,u,v,gate,a,b,ok,post,done⟩
  have proof := LaneStartTarget.result many ready a b rt ok
  rw [done,LaneStartFinish.Result] at proof
  obtain ⟨n,l,terms,_,valid,out⟩ := proof
  exact ⟨mb,rb,n,l,allow,terms,valid,LaneStartLedger.received many ready a b rt ok out valid⟩

theorem run : GovernProof.Success (LaneStart.entry p s) ↔ Allows s p xs len env addr find := by
  constructor
  · rintro ⟨post,hit⟩
    obtain ⟨mb,rb,_,_,rule,_⟩ := posted many rt tag unique hit
    exact ⟨mb,rb,rule⟩
  · rintro ⟨mb,rb,rule⟩
    obtain ⟨t,u,v,gate,a,b,ok,post,done⟩ := (plan many rt tag unique).mp rule
    rw [dispatch rt.services.initial.tab.wire rt.services.initial.tab.below many tag]
    simp only [GovernProof.Success,LaneStartRoute.run,bind_ok_iff,OwnerContext.one]
    exact ⟨post,s,gate,mb,t,a,rb,u,b,v,ok,done⟩

end Program.LaneStartRun
