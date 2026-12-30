import LaneStartPrediction

namespace Program.LaneStartBank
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

structure Input (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) (find : Find) : Prop where
  wire : ValidSerializedInput s p xs len
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  distinct : 14 ≤ xs.length → Unique s p xs
  services : 14 ≤ xs.length → Select s p len xs → Runtime s p len xs env addr find

def floor (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  funds post (payer p xs) = 0 ∨ 128*s.rent.lamportsPerByteYear.toNat ≤ funds post (payer p xs)

def settled (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (step : SvmStep Unit) :
    Option SvmState :=
  match step with
  | .err _ _ => none
  | .ok _ post => if funds post (payer p xs) = 0 ∨
      128*s.rent.lamportsPerByteYear.toNat ≤ funds post (payer p xs) then some post else none

def Matches (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (x : LaneStartHost.Receipt) :=
  images s post p xs = x.rows ∧ balances post p xs = x.balances ∧
    post.logs = (OwnerTriple.logged s x.events).logs ∧ funds post (payer p xs) = x.remainder

def host (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (env : Governance.Env) (addr : List Bytes → Option Key) (find : Find) :=
  LaneStartHost.commit (runtime s env addr) (attempt s p len xs env addr find)

variable (ctx : Input s p xs len env addr find)
include ctx

theorem complete : Receipt s p xs len env addr find (LaneStart.entry p s) := by
  by_cases many : 14 ≤ xs.length
  · by_cases tag : Select s p len xs
    · have svc := ctx.services many tag
      cases hit : LaneStart.entry p s with
      | ok x post =>
        cases x
        exact LaneStartRun.posted many svc tag (ctx.distinct many) hit
      | err e post =>
        refine ⟨?_,LaneStartReceipt.failure many svc tag hit,rfl⟩
        intro allowed
        obtain ⟨_,ok⟩ := (LaneStartRun.run many svc tag (ctx.distinct many)).mpr allowed
        rw [hit] at ok
        contradiction
    obtain ⟨_,no⟩ := wrong ctx.wire ctx.low many tag
    rw [no,Receipt]
    exact ⟨by rintro ⟨k,b,plan⟩;exact tag (LaneStartPrediction.valid plan.1).1,
      .inl ⟨.inr tag,rfl⟩,rfl⟩
  rw [small ctx.wire (by omega),Receipt]
  exact ⟨by rintro ⟨k,b,plan⟩;exact many (Nat.le_of_eq plan.2.2.1.2.2.1.symm),
    .inl ⟨.inl (by omega),rfl⟩,rfl⟩

omit ctx in
theorem events (rt : FirmWriteRule.Runtime) (slot : Ptr) (m b pos lane : Raw) (data : Bytes)
    (y : LaneEndRule.State) :
    LaneStartWire.logs slot m b (ProducerRegistration.allocated rt pos data) lane y =
      LaneStartWire.logs slot m b pos lane y := by
  simp only [LaneStartWire.logs,LaneEndEvents.budgetEvent,ProducerRegistration.allocated]

omit ctx in
theorem outputRead (rt : FirmWriteRule.Runtime) (mb rb : UInt8) (n lots : Ptr) :
    let x := output s p xs rt mb rb (model s p xs n lots)
    x.rows = projected s p xs rt mb rb n lots ∧ x.balances = ledger s p xs ∧
      x.events = LaneStartImages.logs s p xs rt rb n lots ∧
      x.remainder = funds s (payer p xs) - (cost s 157 + cost s 191) :=
  by
    refine ⟨rfl,rfl,?_,rfl⟩
    dsimp only [output]
    rw [events]
    rfl

theorem matched (hit : LaneStart.entry p s = .ok () post) :
    ∃ x, attempt s p len xs env addr find = some x ∧ Matches s post p xs x ∧ xs.length = 14 := by
  have h := complete ctx
  rw [hit,Receipt] at h
  obtain ⟨mb,rb,n,lots,rule,sig,valid,write⟩ := h
  have size := rule.2.2.1.2.2.1
  have pre := LaneStartPrediction.project (ctx.distinct (Nat.le_of_eq size.symm)) rule sig valid
  refine ⟨_,pre,?_,size⟩
  obtain ⟨a,b,c,d⟩ := outputRead (s:=s) (p:=p) (xs:=xs) (runtime s env addr) mb rb n lots
  unfold Matches
  rw [a,b,c,d]
  have cash := write.money
  simp only [balances,ledger,List.cons.injEq] at cash
  exact ⟨write.records,write.money,write.emitted,cash.2.1⟩

theorem committed :
    (host s p len xs env addr find).isSome = true ↔
      ∃ post, LaneStart.entry p s = .ok () post ∧ floor s post p xs := by
  cases hit : LaneStart.entry p s with
  | ok x post =>
    cases x
    obtain ⟨x,yes,matchOut,_⟩ := matched ctx hit
    simp [host,LaneStartHost.commit,yes,floor,matchOut.2.2.2,ProducerRegistration.rent,runtime]
  | err e post =>
    have proof := complete ctx
    rw [hit,Receipt] at proof
    simp [host,LaneStartPrediction.denied proof.1,LaneStartHost.commit]

end Program.LaneStartBank
