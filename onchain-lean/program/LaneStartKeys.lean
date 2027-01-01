import LaneEndProjected
import LaneStartDistinct

namespace Program.LaneStartKeys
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

open LaneStartScope (Scope Away later together)
open MakerDynamic (data name)
open LaneStartWire (Find)
variable (wire : BankObserved.Input s p xs len) (many : 14 ≤ xs.length)
open BankOriginal (Unique)
open LaneStartOriginal (Early)
variable {accounts : List Raw} {cash : List Nat} {find : Find}

structure Context (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (env : Governance.Env) (addr : List Bytes → Option Key) (keys : Nat → Key) (find : Find) : Prop where
  wire : BankObserved.Input s p xs len
  canonical : BankAlias.Canonical xs keys
  original : Unique xs → 14 ≤ xs.length → Select s p len xs → LaneStartTarget.Runtime s p len xs env addr find
  first : 14 ≤ xs.length → Early xs → ∀ t k, openPos p len xs s = .ok k t →
    Call s t (payer p xs) (position p xs) 157
  second : 14 ≤ xs.length → Early xs → ∀ t u k b, openPos p len xs s = .ok k t →
    openLane p len xs t = .ok b u → Call t u (payer p xs) (lane p xs) 191 ∧ 1160 < u.stackSp.toNat ∧ u.stackSp.toNat % 8 = 0

variable (ctx : Context s p len xs env addr keys find)
include ctx

theorem original (ok : LaneStart.entry p s = .ok () post) : Unique xs := by
  by_cases many : 14 ≤ xs.length
  · by_cases tag : Select s p len xs
    · rw [dispatch ctx.wire.wire ctx.wire.low many tag] at ok
      simp only [LaneStartRoute.run,bind_ok_iff,OwnerContext.one] at ok
      obtain ⟨x,gate,k,t,a,b,u,r,v,valid,done⟩ := ok
      obtain ⟨early,eq,_⟩ := LaneStartOriginal.early ctx.wire many gate
      subst x
      obtain ⟨call,room,aligned⟩ := ctx.second many early _ _ _ _ a r
      exact LaneStartDistinct.unique ctx.wire many early
        (together (ctx.first many early _ _ a) call) room aligned valid done
    obtain ⟨_,err⟩ := wrong ctx.wire.wire ctx.wire.low many tag
    rw [err] at ok
    contradiction
  rw [small ctx.wire.wire (by omega)] at ok
  contradiction

theorem refused (no : ¬ Unique xs) :
    ∃ e post, LaneStart.entry p s = .err e post ∧ OwnerReceipt.visible s (.err e post) = s := by
  cases hit : LaneStart.entry p s with
  | ok x post =>
    cases x
    exact (no (original ctx hit)).elim
  | err e post => exact ⟨e,post,rfl,rfl⟩

theorem names (rows : LaneEndProjected.Matches s p xs keys accounts) :
    (accounts.map (·.account.key)).Nodup ↔ Unique xs := by
  constructor
  · exact fun unique => (BankAlias.distinct ctx.canonical).mpr (LaneEndProjected.names rows unique)
  · intro unique
    have distinct := (BankAlias.distinct ctx.canonical).mp unique
    rw [rows.names,List.Nodup,List.pairwise_map,List.pairwise_iff_getElem]
    intro i j hi hj lt
    rw [List.length_range] at hi hj
    rw [List.getElem_range,List.getElem_range]
    exact distinct j hj i lt


theorem input (unique : Unique xs) : LaneStartBank.Input s p xs len env addr find := by
  refine ⟨ctx.wire.wire,ctx.wire.low,?_,ctx.original unique⟩
  intro many
  have rows := LaneEndProjected.original (s:=s) (p:=p) ctx.canonical unique
  have distinct := (names ctx rows).mpr unique
  have extra : ∀ i, i < 14 → i < xs.length := by omega
  unfold LaneStartDecision.Unique
  rw [BankTable.records,List.map_map,List.Nodup,List.pairwise_map,List.pairwise_iff_getElem] at distinct
  have equal : LaneStartLedger.slots s p xs = (List.range 14).map (BankTable.record s p xs) := rfl
  rw [equal,List.map_map,List.Nodup,List.pairwise_map,List.pairwise_iff_getElem]
  intro i j hi hj lt
  rw [List.length_range] at hi hj
  rw [List.getElem_range,List.getElem_range]
  have d := distinct i j (by rw [List.length_range];exact extra i hi)
    (by rw [List.length_range];exact extra j hj) lt
  rw [List.getElem_range,List.getElem_range] at d
  exact d

end Program.LaneStartKeys
