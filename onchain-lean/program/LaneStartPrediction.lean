import LaneStartReceipt

namespace Program.LaneStartPrediction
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

def attempt (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (env : Governance.Env) (addr : List Bytes → Option Key) (find : Find) :=
  if xs.length = 14 then
    LaneStartHost.attempt (runtime s env addr) find (message s p xs len) (slots s p xs) (balances s p xs)
  else none

def remainder (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  let amount := funds s (payer p xs)
  let total := cost s 157 + cost s 191
  amount = total ∨ total + 128*s.rent.lamportsPerByteYear.toNat ≤ amount

def output (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (rt : FirmWriteRule.Runtime) (mb rb : UInt8) (y : LaneEndRule.State) : LaneStartHost.Receipt :=
  let a := row s p xs
  let i := ProducerRegistration.allocated rt (a 7) (LaneStartWire.positionData (a 4) (a 5) mb y.money.lane)
  let l := ProducerRegistration.allocated rt (a 8) (LaneStartWire.laneData (a 3) (a 5) (a 7)
    (a 11) (a 12) rb y.baseLimit)
  ⟨rows (a 0) (a 1) (a 2) (a 3) (LaneEndWire.writeMargin (a 4) y) (a 5)
    (LaneEndWire.writeBudget (a 6) y) i l (a 9) (a 10) (a 11) (a 12) (a 13) [],
    ledger s p xs,LaneStartWire.logs rt.env.slot (a 4) (a 6) i l y,
    funds s (payer p xs) - (cost s 157 + cost s 191)⟩

theorem valid (req : requests s p xs len env addr = some (mb,rb)) :
    Select s p len xs ∧ funds s (accPtr p xs 7) = 0 ∧ funds s (accPtr p xs 8) = 0 := by
  unfold requests LaneStartHost.both at req
  simp only [Bind.bind,Option.bind_eq_some_iff] at req
  obtain ⟨k,one,rest⟩ := req
  unfold LaneStartHost.first slots balances at one
  cases m : funds s (accPtr p xs 7) with
  | succ => rw [m] at one;contradiction
  | zero =>
    rw [m] at one
    unfold balances at rest
    cases r : funds s (accPtr p xs 8) with
    | succ => rw [r] at rest;contradiction
    | zero =>
      have head : (message s p xs len).take 8 == LaneStartWire.selector := by
        cases test : (message s p xs len).take 8 == LaneStartWire.selector with
        | true => rfl
        | false =>
          simp only [rows,test,Bool.false_and] at one
          contradiction
      have eq := beq_iff_eq.mp head
      have size := congrArg List.length eq
      rw [List.length_take,message,BankWire.length,show LaneStartWire.selector.length = 8 by rfl] at size
      exact ⟨⟨by omega,eq⟩,rfl,rfl⟩

def guardFor (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : FirmWriteRule.Runtime) (find : Find) :=
  let a := row s p xs
  LaneStartHost.cost rt ≤ funds s (payer p xs) && decide ((slots s p xs).map (·.account.key)).Nodup &&
    LaneStartWire.identities rt.env (a 0) (a 1) (a 2) (a 3) (a 4) (a 5) (a 6) (a 9) (a 10) &&
    24 ≤ (message s p xs len).length &&
    (ProducerRule.check (a 9) (a 10) (key (a 3) 174)).isNone &&
    LaneStartWire.publications find (a 3) (a 5) (a 7) (a 11) (a 12)

theorem test (count : xs.length = 14) :
    guardFor s p len xs (runtime s env addr) find = true ↔
    cost s 157 + cost s 191 ≤ funds s (payer p xs) ∧ Unique s p xs ∧
    Checks s p xs len (runtime s env addr) ∧ Bound s p xs find := by
  simp only [guardFor,fees,Bool.and_eq_true,decide_eq_true_eq,message,BankWire.length,
    Option.isNone_iff_eq_none,Unique,Checks,LaneStartLate.Roles,LaneStartApproval.Approved,
    Bound,count,true_and,and_assoc]

theorem expand (count : xs.length = 14) (m : funds s (accPtr p xs 7) = 0)
    (r : funds s (accPtr p xs 8) = 0) :
    attempt s p len xs env addr find = (do
      let (mb,rb) ← requests s p xs len env addr
      guard (guardFor s p len xs (runtime s env addr) find)
      let y ← LaneStartEconomics.prediction (row s p xs 4) (row s p xs 6) (message s p xs len)
      return output s p xs (runtime s env addr) mb rb y) := by
  simp only [attempt,count,ite_true,LaneStartHost.attempt,requests,balances,m,r,
    output,ledger,fees,ProducerRent.price s env addr 157,ProducerRent.price s env addr 191]
  rfl

theorem empty (x : LaneStartHost.Receipt)
    (yes : attempt s p len xs env addr find = some x) :
    xs.length = 14 ∧ funds s (accPtr p xs 7) = 0 ∧ funds s (accPtr p xs 8) = 0 := by
  unfold attempt at yes
  split at yes
  · rename_i count
    unfold LaneStartHost.attempt balances at yes
    cases m : funds s (accPtr p xs 7) with
    | succ => rw [m] at yes;contradiction
    | zero =>
      rw [m] at yes
      cases r : funds s (accPtr p xs 8) with
      | succ => rw [r] at yes;contradiction
      | zero => exact ⟨count,rfl,rfl⟩
  · contradiction

theorem admitted {x : LaneStartHost.Receipt}
    (yes : attempt s p len xs env addr find = some x) : Unique s p xs ∧ Allows s p xs len env addr find := by
  obtain ⟨count,m,r⟩ := empty x yes
  rw [expand count m r] at yes
  simp only [Bind.bind,Option.bind_eq_some_iff] at yes
  obtain ⟨⟨mb,rb⟩,req,rest⟩ := yes
  cases check : guardFor s p len xs (runtime s env addr) find with
  | false => simp [check,guard] at rest
  | true =>
    obtain ⟨cash,distinct,checks,bound⟩ := (test count).mp check
    rw [check] at rest
    obtain ⟨_,_,y,rule,_⟩ := rest
    exact ⟨distinct,mb,rb,req,cash,checks,bound,y,rule⟩

theorem denied (no : ¬Allows s p xs len env addr find) : attempt s p len xs env addr find = none := by
  cases eq : attempt s p len xs env addr find with
  | none => rfl
  | some x => exact False.elim (no (admitted eq).2)

theorem project (unique : Unique s p xs) (rule : Plan s p xs len env addr find mb rb)
    (sig : Terms s p len xs n lots) (yes : Valid (row s p xs 4) (row s p xs 6) n lots) :
    attempt s p len xs env addr find = some (output s p xs (runtime s env addr) mb rb (model s p xs n lots)) := by
  obtain ⟨req,cash,checks,can⟩ := rule
  have count := checks.2.2.1
  obtain ⟨_,m,r⟩ := valid req
  have permit := (test count).mpr ⟨cash,unique,checks,can.1⟩
  have pred := (LaneStartEconomics.predict (m:=row s p xs 4) (b:=row s p xs 6)
    (y:=model s p xs n lots) sig.1 sig.2).mpr ⟨yes,rfl⟩
  rw [expand count m r]
  simp only [Bind.bind,req,Option.bind_some,permit,pred]
  rfl

end Program.LaneStartPrediction
