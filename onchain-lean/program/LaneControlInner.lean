import LaneControlAdvance
import MakerManageComplete

namespace Program.LaneControlInner
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneControlRoute
open MakerDynamic (data name)
open GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankOriginal (Unique)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : LaneControlRule.Env} {keys : Nat → Key}
open LaneControlAccess (request)
open LaneControlRule (target attempt)
open LaneControlDecision (Callee Last)
open LaneControlWire (payload)
open MakerManageRule (changed configured)

structure Input where
  state : SvmState
  origin : Ptr
  slots : List SerializedAccSpec
  len : Ptr
  keys : Nat → Key

def pid (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : LaneControlRule.Env) :=
  LaneControlRule.producer e (row s p xs 4).account.key

def allowed (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : LaneControlRule.Env) :=
  Callee e (row s p xs 0) (row s p xs 3) (row s p xs 4) (row s p xs 6)
    (message s p xs len)

def updated (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  changed (target (row s p xs 6)) (payload (message s p xs len))

def event (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  configured (target (row s p xs 6)) (payload (message s p xs len))

def execute (a : Input) := MakerManage.entry a.origin a.state

/-- Runtime serialization of the nested instruction. It fixes the three
roles and message but leaves both authorization and shape open. -/
structure Serialization (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : LaneControlRule.Env) (a : Input) : Prop where
  input : MakerManageBank.Context a.state a.origin a.slots a.len (pid s p xs e) a.keys
  size : a.slots.length = 3
  distinct : Unique a.slots
  who : row a.state a.origin a.slots 0 = LaneControlRule.signer (row s p xs 0)
  controller : row a.state a.origin a.slots 1 = LaneControlRule.signer (row s p xs 3)
  publication : row a.state a.origin a.slots 2 = target (row s p xs 6)
  bytes : message a.state a.origin a.slots a.len = payload (message s p xs len)

variable {a : Input} (h : Serialization s p len xs e a)
    (caller : request s p len xs e)
include h caller

theorem decision :
    MakerManageInput.Accept a.state a.origin a.slots a.len (pid s p xs e) a.keys ↔
      allowed s p len xs e := by
  have shape := LaneControlWire.map caller.2.1
  have width : a.len.toNat = 485 := by
    have fit := congrArg List.length h.bytes
    rw [shape.length,message,BankWire.length] at fit
    exact fit
  have tag : MakerManageRoute.Select a.state a.origin a.len a.slots :=
    ⟨by omega,by rw [h.bytes,shape.tag]⟩
  simp only [MakerManageInput.decision h.input,h.size,h.distinct,tag,MakerManageBank.Prepared,
    MakerManageInput.arg,h.bytes,h.who,h.controller,h.publication,width,true_and]
  change (_ ∧ 485 ≤ 485) ∧ _ ↔ _
  rw [and_iff_left (Nat.le_refl _)]
  rfl

theorem returned (ok : execute a = .ok () post) :
    allowed s p len xs e ∧ row post a.origin a.slots 2 = updated s p len xs ∧
    traceOf post = traceOf (OwnerTriple.logged a.state [event s p len xs]) := by
  have receipt := MakerManageComplete.complete h.input
  rw [←show execute a = MakerManage.entry _ _ from rfl,ok,MakerManageComplete.Receipt] at receipt
  obtain ⟨valid,_,_,result,_,_,_,log⟩ := receipt
  have yes := (decision h caller).mp valid
  have call := LaneControlDecision.call (e:=e) (o:=row s p xs 0) (c:=row s p xs 3)
    (p:=row s p xs 4) (b:=row s p xs 6) caller.2.1
  rw [yes.1,yes.2,Bool.true_and,ite_eq_left rfl] at call
  rw [MakerSigned.rows h.size,MakerSigned.rows h.size,MakerManageInput.arg,h.who,
    h.controller,h.publication,h.bytes] at result
  rw [MakerManageInput.arg,h.publication,h.bytes] at log
  have equal := Option.some.inj (call.symm.trans result)
  exact ⟨yes,Option.some.inj (congrArg (fun x => x.1[2]?) equal.symm),log⟩

theorem error {code : Ptr} (no : execute a = .err code post) :
    ¬allowed s p len xs e ∧ traceOf post = traceOf a.state ∧
      OwnerReceipt.visible a.state (.err code post) = a.state := by
  have receipt := MakerManageComplete.complete h.input
  rw [←show execute a = MakerManage.entry _ _ from rfl,no,MakerManageComplete.Receipt] at receipt
  exact ⟨mt (decision h caller).mpr receipt.1,receipt.2⟩

end Program.LaneControlInner
