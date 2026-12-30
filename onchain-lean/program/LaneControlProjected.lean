import LaneControlAliases

namespace Program.LaneControlProjected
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
open LaneControlInner (allowed updated event)
open LaneControlPrefix (Staged preflight finish)
open LaneControlPacket (Packet roles)
open LaneControlTable (invoke views)
open CpiInvokeAuto
variable {seeds b : Ptr}
open LaneControlInner (execute Serialization)
open LaneControlSend (Prepared Book)
variable {a : LaneControlInner.Input} {inner : SvmState}
open LaneControlBridge (Returned publication Event)
open LaneControlDepth (room advance)
open LaneControlFront (image)
open AccountView (dataPtr)
open LaneControlTail (applyBook last)
open LaneControlCommit (Output)
open LaneControlRule (Receipt committed)

open LaneEndProjected (Matches)
open LaneControlAliases (Layout)
open LaneControlResult (Observed)
variable {accounts : List Raw}

structure Context (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (keys : Nat → Key) (e : LaneControlRule.Env) : Prop where
  wire : BankObserved.Input s p xs len
  canonical : BankAlias.Canonical xs keys
  program : BankWire.program s p xs len = e.clearing.env.clearing
  space : 1200 ≤ s.stackSp.toNat
  align : s.stackSp.toNat % 8 = 0
  lookup : Layout s p len xs → LaneControlFront.Front s p xs e →
    FirmPermit.Service s (owner p xs) (reg p xs) (lane p xs) (LaneControlRoute.program p xs len)
      (row s p xs 1) (row s p xs 2) e.clearing.env
  find : Layout s p len xs → LaneControlFront.Front s p xs e → ∀ t,
    identify p len xs s = .ok () t →
    LaneControlSigner.search t (lane p xs) (LaneControlRoute.program p xs len) =
      e.clearing.find (LaneControlRule.seeds (row s p xs 2))
  runtime : Layout s p len xs → LaneControlBridge.Runtime s p len xs e

def predicted (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : LaneControlRule.Env)
    (accounts : List Raw) := attempt e (message s p xs len) accounts

def Refusal (s post : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : LaneControlRule.Env)
    (accounts : List Raw) (x : Receipt) (err : Ptr) :=
  x.success = false ∧ x.rows = accounts ∧ LaneControlRule.committed x = [] ∧
  OwnerReceipt.visible s (.err err post) = s ∧
  (Observed s post p len xs e x ∨
    (¬Layout s p len xs ∧ x.called = false ∧ x.events = [] ∧ traceOf post = traceOf s))

def Result (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : LaneControlRule.Env)
    (accounts : List Raw) (x : Receipt) : SvmStep Unit → Prop
  | .ok _ post => Layout s p len xs ∧ x.success = true ∧ x.rows = BankTable.records post p xs ∧
      LaneControlRule.committed x = [event s p len xs] ∧ Output s post p len xs ∧
      Observed s post p len xs e x
  | .err err post => Refusal s post p len xs e accounts x err

variable (ctx : Context s p len xs keys e) (rows : Matches s p xs keys accounts)
include ctx

theorem access (ok : Layout s p len xs) : LaneControlAccess.Context s p len xs e := by
  have image := LaneEndProjected.original (s:=s) (p:=p) ctx.canonical ok.1
  exact ⟨⟨ctx.wire.wire,ctx.wire.low,ok.1⟩,ok.2.1,ok.2.2,
    (LaneControlAliases.names ctx.canonical image).mpr ok.1,ctx.program,ctx.space,
    ctx.align,ctx.lookup ok,ctx.find ok⟩

include rows

theorem complete : Result s p len xs e accounts (predicted s p len xs e accounts)
    (LaneControl.entry p s) := by
  by_cases ok : Layout s p len xs
  · have receipt := LaneControlOutcome.complete (access ctx ok) (ctx.runtime ok)
    rw [rows.original ok.1]
    cases op : LaneControl.entry p s with
    | ok x post =>
      rw [op,LaneControlResult.ReceiptOf] at receipt
      exact ⟨ok,receipt⟩
    | err c post =>
      rw [op,LaneControlResult.ReceiptOf] at receipt
      obtain ⟨denied,unchanged,logs,visible,trace⟩ := receipt
      exact ⟨denied,unchanged,logs,visible,.inl trace⟩
  obtain ⟨code,post,bad,silent⟩ := LaneControlAliases.silent ctx.wire ok
  rw [bad,predicted,LaneControlAliases.initial ctx.canonical rows ok]
  exact ⟨rfl,rfl,rfl,rfl,.inr ⟨ok,rfl,rfl,silent⟩⟩

theorem accepted : (predicted s p len xs e accounts).success = true ↔
    ∃ post, LaneControl.entry p s = .ok () post ∧ Output s post p len xs ∧
      (predicted s p len xs e accounts).rows = BankTable.records post p xs ∧
      LaneControlRule.committed (predicted s p len xs e accounts) = [event s p len xs] := by
  have receipt := complete ctx rows
  constructor
  · intro yes
    cases op : LaneControl.entry p s with
    | ok x post =>
      cases x
      rw [op,Result] at receipt
      exact ⟨post,rfl,receipt.2.2.2.2.1,receipt.2.2.1,receipt.2.2.2.1⟩
    | err c post =>
      rw [op,Result] at receipt
      rw [receipt.1] at yes
      contradiction
  · rintro ⟨post,op,_⟩
    rw [op,Result] at receipt
    exact receipt.2.1

theorem refused : (predicted s p len xs e accounts).success = false ↔
    ∃ c post, LaneControl.entry p s = .err c post ∧
      Refusal s post p len xs e accounts (predicted s p len xs e accounts) c := by
  have receipt := complete ctx rows
  constructor
  · intro no
    cases op : LaneControl.entry p s with
    | ok x post =>
      rw [op,Result] at receipt
      rw [receipt.2.1] at no
      contradiction
    | err c post =>
      rw [op,Result] at receipt
      exact ⟨c,post,rfl,receipt⟩
  · rintro ⟨_,_,_,proof⟩
    exact proof.1

end Program.LaneControlProjected
