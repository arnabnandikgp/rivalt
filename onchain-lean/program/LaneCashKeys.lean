import LaneCashShard

namespace Program.LaneCashKeys
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput CollectTable CollectView
open AccountView (dataPtr keyPtr)
open Governance (Env)
variable {s t u : SvmState} {ctx q acc pid domain : Ptr} {xs : List Raw} {used : List Key}
  {k dom : Key} {x : Raw} {e : Env}
open CollectShardCheck (Valid Links)
open CollectShard (Derived)
variable {slot : Ptr} {market : UInt32}
open LaneCashWire (Accounts)
open LaneCashPlan (load)
open LaneCashSchema (valid)
variable {a : Accounts} {l pool : Raw} {lk pk : Key}

structure Keys (e : Env) (a : Accounts) (lk pk : Key) (market : UInt32) : Prop where
  ledger : ∃ b, e.derive (LaneEndWitness.ledgerSeeds a.domain) = some (lk,b)
  shard : ∃ b, e.derive [Creation.seed "settle",LaneCashWire.market a,Creation.zeros 2] = some (pk,b)
  name : LaneCashWire.market a = encode 4 market.toNat

def selected (e : Env) (a : Accounts) (xs : List Raw) (lk pk : Key) (market : UInt32) (l pool : Raw) :=
  RiskWire.lookup xs lk = some l ∧ valid e l a.domain.account.key ∧
    RiskWire.lookup xs pk = some pool ∧ Valid e pool a.domain.account.key market

theorem marketEq (pool : Raw) (sz : pool.data.length = 88) (market : UInt32) :
    Governance.field pool 42 4 = encode 4 market.toNat ↔
      Wire.read pool.data 42 4 = market.toNat := by
  have dataAt := CollectLogFields.field pool.data 42 4 (by omega)
  constructor
  · intro eq
    exact (congrArg decode eq).trans (roundTrip _ _ market.toNat_lt)
  · intro eq
    exact dataAt.2.trans (congrArg (encode 4) eq)

theorem sameMarket (name : LaneCashWire.market a = encode 4 market.toNat) :
    (pool.account.writable && RiskWire.schema e.runtime pool 88 [26,72,44,58,203,99,183,81] &&
      key pool 10 == a.domain.account.key && Governance.field pool 42 4 == LaneCashWire.market a &&
      Wire.read pool.data 46 2 == 0) ↔ Valid e pool a.domain.account.key market := by
  simp only [Bool.and_eq_true,beq_iff_eq,and_assoc,Valid,name]
  apply and_congr_right
  intro _
  apply and_congr_right
  intro schema
  have sz : pool.data.length = 88 := ((CollectShardCheck.header e pool).mpr schema).2.2.1
  rw [marketEq pool sz]

theorem rule (keys : Keys e a lk pk market) :
    load e a xs = some (l,pool) ↔ selected e a xs lk pk market l pool := by
  obtain ⟨⟨bl,ledger⟩,⟨bp,shard⟩,name⟩ := keys
  simp [load,ledger,shard,Option.bind_eq_some_iff,guard,selected,valid,and_assoc]
  <;> grind [sameMarket]

end Program.LaneCashKeys
