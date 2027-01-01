import ProducerLedger

namespace Program.ProducerDecision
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
open ProducerRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open ProducerPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}
open ProducerFront (Prepared)
open ProducerServices (Services balance)
open ProducerScope (Scope Away retained together later)
open ProducerApproval (gateApproval verify Approved)
variable (h : Services s p len xs env addr) (many : 9 ≤ xs.length)
    (front : Prepared s p xs len env addr)
    (a : openMargin p len xs s = .ok mb t) (b : openReg p len xs t = .ok rb u)
open ProducerLayout (marginImage registrationImage)
variable (ok : late p len xs u = .ok () v) (saved : finish p xs mb rb v = .ok () post)
open CreateBank (cost Allocated)
open ProducerRegistration (allocated firstCall bothCalls attempts funded)
open ProducerLate (Checks)
open ProducerLedger (slots balances result ledger Written)

def requests (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) :=
  bothCalls (runtime s env addr) (message s p xs len) (slots s p xs) (balances s p xs)

def Plan (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) (mb rb : UInt8) :=
  requests s p xs len env addr = some (mb,rb) ∧ cost s 1698 + cost s 215 ≤ funds s (payer p xs) ∧
    Checks s p xs len (runtime s env addr)

def Allows (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) :=
  ∃ mb rb, Plan s p xs len env addr mb rb

def Pass (s t u v : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (mb rb : UInt8) :=
  gate p len xs s = .ok () s ∧ openMargin p len xs s = .ok mb t ∧
    openReg p len xs t = .ok rb u ∧ late p len xs u = .ok () v

theorem fees (s : SvmState) (env : Governance.Env) (addr : List Bytes → Option Key) :
    ProducerRegistration.cost (runtime s env addr) = cost s 1698 + cost s 215 := by
  rw [ProducerRegistration.cost,ProducerRent.price s env addr 1698,ProducerRent.price s env addr 215]
  rfl

variable (tag : Select s p len xs)
include h many

theorem projected :
    balances s p xs = money (funds s (accPtr p xs 0)) (funds s (payer p xs))
      (funds s (cfg p xs)) (funds s (dom p xs)) (balance xs 4) (balance xs 5)
      (funds s (producer p xs)) (funds s (code p xs)) (funds s (system p xs)) [] := by
  have ma : funds s (margin p xs) = (balance xs 4).toNat :=
    congrArg UInt64.toNat (ProducerServices.linked h many (i := 4) (by omega)).funds
  have ra : funds s (reg p xs) = (balance xs 5).toNat :=
    congrArg UInt64.toNat (ProducerServices.linked h many (i := 5) (by omega)).funds
  rw [balances,ma,ra]

theorem requested :
    requests s p xs len env addr = some (mb,rb) ↔
    Prepared s p xs len env addr ∧ ProducerRent.Request s (payer p xs) env
      (row s p xs 1) (row s p xs 4) (row s p xs 5) (row s p xs 8)
      (balance xs 4) (balance xs 5) (message s p xs len) mb rb := by
  rw [requests,projected h many]
  exact ProducerPlan.two

theorem calls (ready : Prepared s p xs len env addr) :
    ProducerRequests.Calls s (payer p xs) (margin p xs) (reg p xs) (system p xs)
      (program p xs len) (ix p xs) (row s p xs 4) (row s p xs 5)
      (attempts (runtime s env addr) (message s p xs len) (slots s p xs) (balances s p xs)) := by
  rw [projected h many]
  exact ProducerRequests.calls (ProducerServices.rent h many ready) ready

include tag

theorem plan : Plan s p xs len env addr mb rb ↔ ∃ t u v, Pass s t u v p xs len mb rb := by
  have gateRule := ProducerFront.check (addr := addr) h.initial many tag s
  constructor
  · rintro ⟨req,fits,tests⟩
    obtain ⟨ready,alloc⟩ := (requested h many).mp req
    obtain ⟨u,t,a,b⟩ := (ProducerRent.openBoth (ProducerServices.rent h many ready)).mpr ⟨alloc,fits⟩
    obtain ⟨v,ok⟩ := (ProducerLate.spec h many ready a b).iff.mpr tests
    exact ⟨t,u,v,gateRule.mpr ⟨ready,rfl⟩,a,b,ok⟩
  · rintro ⟨t,u,v,gate,a,b,ok⟩
    have ready := (gateRule.mp gate).1
    obtain ⟨alloc,fits⟩ := (ProducerRent.chargeBoth (ProducerServices.rent h many ready) a b).1
    exact ⟨(requested h many).mpr ⟨ready,alloc⟩,fits,
      (ProducerLate.spec h many ready a b).iff.mp ⟨v,ok⟩⟩

theorem run : (∃ post, ProducerEnroll.entry p s = .ok () post) ↔ Allows s p xs len env addr := by
  rw [ProducerRoute.dispatch h.initial.tab.wire h.initial.tab.below many tag]
  simp only [ProducerRoute.run,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨_,_,gate,mb,t,a,rb,u,b,v,ok,_⟩
    have same := ((ProducerFront.check (addr := addr) h.initial many tag _).mp gate).2
    subst_vars
    exact ⟨mb,rb,(plan h many tag).mpr ⟨t,u,v,gate,a,b,ok⟩⟩
  · rintro ⟨mb,rb,allow⟩
    obtain ⟨t,u,v,gate,a,b,ok⟩ := (plan h many tag).mp allow
    have ready := ((ProducerFront.check (addr := addr) h.initial many tag _).mp gate).1
    obtain ⟨post,save,_⟩ := ProducerLayout.finishable h many ready a b ok
    exact ⟨post,s,gate,mb,t,a,rb,u,b,v,ok,save⟩

end Program.ProducerDecision
