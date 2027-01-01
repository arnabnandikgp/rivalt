import LaneStartLedger

namespace Program.LaneStartDecision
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
open LaneStartLedger (slots balances ledger images projected)
open ProducerServices (balance)
def Unique (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  ((slots s p xs).map (·.account.key)).Nodup

theorem prefixKeys {ks : List Key} {k : Key} (yes : ks.Nodup) (get : ks[13]? = some k)
    (tail : k ∈ ks.drop 13) :
    (decide (ks.take 9).Nodup && match ks[13]? with
    | some id => !(ks.take 13).contains id
    | none => false) = true := by
  have split (n : Nat) : (ks.take n ++ ks.drop n).Nodup := by rw [List.take_append_drop];exact yes
  have a := (List.nodup_append.mp (split 9)).1
  have b := (List.nodup_append.mp (split 13)).2.2
  have no : k ∉ ks.take 13 := fun h => b k h k tail rfl
  simp [a,get,no]

theorem earlyList (a : List Raw) (yes : (a.map (·.account.key)).Nodup)
    (len : 13 < a.length) : LaneStartHost.early a = true := by
  let ks := a.map (·.account.key)
  have le : 13 < ks.length := by simp [ks,len]
  apply prefixKeys (ks:=ks) yes (List.getElem?_eq_getElem le)
  have hi : 0 < (ks.drop 13).length := by simp;omega
  have mem := List.getElem_mem hi
  rw [List.getElem_drop] at mem
  exact mem

theorem early (yes : Unique s p xs) : LaneStartHost.early (slots s p xs) = true :=
  earlyList _ yes (by change 13 < 14;decide)

def requests (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) :=
  LaneStartHost.both (runtime s env addr) (message s p xs len) (slots s p xs) (balances s p xs)

def Plan (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) (find : Find) (mb rb : UInt8) :=
  requests s p xs len env addr = some (mb,rb) ∧ cost s 157 + cost s 191 ≤ funds s (payer p xs) ∧
    Checks s p xs len (runtime s env addr) ∧ Can s p len xs find

def Allows (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) (find : Find) :=
  ∃ mb rb, Plan s p xs len env addr find mb rb

theorem fees (s : SvmState) (env : Governance.Env) (addr : List Bytes → Option Key) :
    LaneStartHost.cost (runtime s env addr) = cost s 157 + cost s 191 := by
  rw [LaneStartHost.cost,ProducerRent.price s env addr 157,ProducerRent.price s env addr 191]
  rfl

variable (unique : Unique s p xs)
include h many
theorem coins :
    balances s p xs = money (funds s (accPtr p xs 0)) (funds s (payer p xs))
      (funds s (cfg p xs)) (funds s (reg p xs)) (funds s (margin p xs)) (funds s (market p xs))
      (funds s (budget p xs)) (balance xs 7) (balance xs 8) (funds s (producer p xs))
      (funds s (code p xs)) (funds s (book p xs)) (funds s (price p xs)) (funds s (system p xs)) [] := by
  have ma : funds s (accPtr p xs 7) = (balance xs 7).toNat :=
    congrArg UInt64.toNat (LaneStartServices.linked h many (i:=7) (by omega)).funds
  have ra : funds s (accPtr p xs 8) = (balance xs 8).toNat :=
    congrArg UInt64.toNat (LaneStartServices.linked h many (i:=8) (by omega)).funds
  rw [balances,ma,ra]

include unique
theorem requested :
    requests s p xs len env addr = some (mb,rb) ↔
    Full s p xs len env addr ∧ LaneStartRent.Request s (payer p xs) env
      (row s p xs 1) (row s p xs 7) (row s p xs 8) (row s p xs 13) (balance xs 7) (balance xs 8)
      (row s p xs 4) (row s p xs 5) (row s p xs 3) mb rb := by
  rw [requests,coins h many]
  exact LaneStartPlan.two (early unique)

theorem calls (ready : Full s p xs len env addr) :
    LaneStartRequests.Calls s (payer p xs) (position p xs) (lane p xs) (system p xs)
      (program p xs len) (margin p xs) (reg p xs) (market p xs) (row s p xs 7) (row s p xs 8)
      (LaneStartHost.calls (runtime s env addr) (message s p xs len) (slots s p xs) (balances s p xs)) := by
  rw [coins h many]
  exact LaneStartRequests.calls (early unique) (rent h many (LaneStartFront.full.mp ready).1) ready

end Program.LaneStartDecision
