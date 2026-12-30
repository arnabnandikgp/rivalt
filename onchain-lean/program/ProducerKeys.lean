import ProducerOriginal
import LaneEndProjected

namespace Program.ProducerKeys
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
open ProducerOriginal (Early)
open ProducerLedger (slots balances result)
open ProducerProjection (prediction remainder)
open ProducerComplete (settled)
open BankOriginal (Unique)
variable {accounts : List Raw} {cash : List Nat}

structure Context (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (env : Governance.Env) (addr : List Bytes → Option Key) (keys : Nat → Key) : Prop where
  wire : BankObserved.Input s p xs len
  canonical : BankAlias.Canonical xs keys
  original : Unique xs → 9 ≤ xs.length → Select s p len xs → Services s p len xs env addr
  first : 9 ≤ xs.length → Early xs → ∀ t k, openMargin p len xs s = .ok k t →
    Call s t (payer p xs) (margin p xs) 1698
  second : 9 ≤ xs.length → Early xs → ∀ t u k b, openMargin p len xs s = .ok k t →
    openReg p len xs t = .ok b u → Call t u (payer p xs) (reg p xs) 215 ∧ 208 < u.stackSp.toNat

variable (ctx : Context s p len xs env addr keys)
include ctx

theorem input (unique : Unique xs) : ProducerReceipt.Input s p xs len env addr :=
  ⟨ctx.wire.wire,ctx.wire.low,ctx.original unique⟩

theorem original (ok : ProducerEnroll.entry p s = .ok () post) : Unique xs := by
  by_cases many : 9 ≤ xs.length
  · by_cases tag : Select s p len xs
    · rw [dispatch ctx.wire.wire ctx.wire.low many tag] at ok
      simp only [ProducerRoute.run,bind_ok_iff,OwnerContext.one] at ok
      obtain ⟨x,gate,k,t,a,b,u,r,v,valid,_⟩ := ok
      obtain ⟨early,eq⟩ := ProducerOriginal.early ctx.wire many gate
      subst x
      obtain ⟨call,room⟩ := ctx.second many early _ _ _ _ a r
      exact ProducerOriginal.unique ctx.wire many early
        (together (ctx.first many early _ _ a) call) room valid
    obtain ⟨_,err⟩ := wrong ctx.wire.wire ctx.wire.low many tag
    rw [err] at ok
    contradiction
  rw [small ctx.wire.wire (by omega)] at ok
  contradiction

theorem refused (no : ¬ Unique xs) :
    ∃ e post, ProducerEnroll.entry p s = .err e post ∧ OwnerReceipt.visible s (.err e post) = s := by
  cases hit : ProducerEnroll.entry p s with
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

theorem same (rows : LaneEndProjected.Matches s p xs keys accounts) (unique : Unique xs)
    (funds : xs.length = 9 → cash = balances s p xs) :
    ProducerAliases.result (runtime s env addr) (message s p xs len) accounts cash =
      prediction s p xs len env addr := by
  rw [ProducerAliases.unique ((names ctx rows).mpr unique),prediction]
  split
  · rename_i nine
    rw [rows.original unique, BankTable.records,nine,funds nine]
    rfl
  · rename_i other
    have lenEq : accounts.length = xs.length := by rw [rows.original unique,BankTable.count]
    unfold ProducerRegistration.run
    split
    · simp at lenEq
      omega
    · rfl

end Program.ProducerKeys
