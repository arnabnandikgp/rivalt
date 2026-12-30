import FirmEnrollLedger

namespace Program.FirmEnrollPlan
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {s t u v w post args : SvmState} {p g o q a b c y pid ix len count : Ptr}
  {gov owner cfg reg cap book sys out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key} {bump : UInt8}
open FirmEnrollRoute
variable {env : Governance.Env}
open FirmEnrollPay FirmEnrollOpen
variable {addr : List Bytes → Option Key}
open FirmEnrollBank
variable (h : Context s p xs len env addr keys) (many : 7 ≤ xs.length)
  (tag : Select s p len xs)
open FirmEnrollFront
open FirmEnrollRequest
open BankSetupMap (Call Outside)
variable {i : Nat}
open FirmEnrollScope FirmEnrollStart
variable (opened : allocating s t p xs len bump)
    (initial : Blank s t u p xs len (rt s env addr).env bump)
    (pre : Front s p xs (rt s env addr).env)
open FirmEnrollAccess
open FirmEnrollInput
open FirmEnrollLedger

def Plan (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) (k : UInt8) :=
  xs.length = 7 ∧ Select s p len xs ∧ request s p xs env addr = some k ∧
    Budget s p xs ∧ Roles s p xs (rt s env addr).env

def Allows (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) :=
  ∃ k out, Plan s p xs len env addr k ∧ result s p xs len (rt s env addr).env k = some out

structure Success (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) (k : UInt8) (out : Raw) : Prop where
  plan : Plan s p xs len env addr k
  done : result s p xs len (rt s env addr).env k = some out
  effect : FirmInstalled.Installed (proto s p xs (rt s env addr).env k) out
    (body s p xs len) (depth s p xs)
  output : Written s post p xs out

def Late (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len code : Ptr)
    (t u : SvmState) :=
  (verify p len xs u = .err code post ∨
    ∃ v, verify p len xs u = .ok () v ∧ write p len xs v = .err code post) ∧
  post.logs = s.logs ∧ t.logs = s.logs

def Failure (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len code : Ptr) :=
  ((xs.length < 7 ∨ ¬Select s p len xs) ∧ post = s) ∨
  (7 ≤ xs.length ∧ Select s p len xs ∧
    (gate p len xs s = .err code post ∨
    (gate p len xs s = .ok () s ∧
      (openBook p len xs s = .err code post ∨
        ∃ t k u, openBook p len xs s = .ok k t ∧
          start p xs k t = .ok () u ∧ Late s post p xs len code t u))))

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) : SvmStep Unit → Prop
  | .ok _ post => ∃ k out, Success s post p xs len env addr k out
  | .err code post => ¬Allows s p xs len env addr ∧ Failure s post p xs len code ∧
      OwnerReceipt.visible s (.err code post) = s

include h many tag

theorem paid (ok : gate p len xs s = .ok () s) (hit : openBook p len xs s = .ok bump t) :
    Front s p xs (rt s env addr).env ∧ allocating s t p xs len bump ∧
      request s p xs env addr = some bump ∧ Budget s p xs := by
  have f := ((check h many s).mp ok).1
  exact ⟨f,(payment h many tag f (free h many hit)).mp hit,
    (execute h many tag).mp ⟨ok,t,hit⟩⟩

include opened initial pre

theorem finish (ok : gate p len xs s = .ok () s) (hit : openBook p len xs s = .ok bump t)
    (call : verify p len xs u = .ok () v) :
    Receipt s p xs len env addr (write p len xs v) := by
  have fact := (paid h many tag ok hit).2.2
  obtain ⟨n,roles⟩ := (spec h many tag opened initial pre).iff.mp ⟨v,call⟩
  obtain ⟨proof,frame⟩ := inner h many tag opened initial pre call
  cases eq : write p len xs v with
  | ok _ post =>
    rw [eq,FirmInstalledWriter.Outcome] at proof
    obtain ⟨out,done,effect,chunk,_⟩ := proof
    have write := saved frame chunk initial.chunk
    exact ⟨bump,out,⟨n,tag,fact.1,fact.2,roles⟩,done,effect,
      readback h many tag opened write done effect⟩
  | err code post =>
    rw [eq,FirmInstalledWriter.Outcome] at proof
    have fr := (spec h many tag opened initial pre).frame _ call
    have logs := (h.call many tag t bump opened).1.logs
    have tr := proof.2.1.trans (fr.trace.trans initial.chunk.write.quiet)
    refine ⟨?_,.inr ⟨many,tag,.inr ⟨ok,.inr ⟨t,bump,u,hit,initial.saved,
      .inr ⟨v,call,eq⟩,(congrArg (fun r => r.2.2.1) tr).trans logs,logs⟩⟩⟩,rfl⟩
    rintro ⟨k,out,plan,done⟩
    have same := Option.some.inj (fact.1.symm.trans plan.2.2.1)
    subst k
    cases (proof.1.symm.trans done)

end Program.FirmEnrollPlan
