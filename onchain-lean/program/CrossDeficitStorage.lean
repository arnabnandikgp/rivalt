import WideStep
import CrossDeficitFilter

namespace Program.CrossDeficitStorage
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}
open CrossDeficitPlan (Track fresh first next addMarket)
variable {acc : Track} {ls : List Nat} {space : Nat}
open CrossDeficitVisible (View)
open CrossDeficitInsert (Table)
open CrossDeficitHold (hold gate insert)
open CollectSequence (bind)
variable {s t u : SvmState} {ctx session a r : Ptr}

open CrossDeficitVector (Written)
open CrossDeficitVisible (write)
open CrossDeficitFilter (commit)
variable {n len : Ptr} {id : UInt32}

def marshal (session n : Ptr) (id : UInt32) : SolanaM Unit := do
  if 103+4*(n+1) <= (← AccountView.dataLen session) then
    CrossDeficitHold.insert (dataPtr session+99) id

def notify (ctx session a r : Ptr) : SolanaM Unit := do
  Wide.negate (ctx+112) (ctx+112)
  gate (dataPtr session) a (ctx+112) (dataPtr r)

def candidate (ctx session : Ptr) (id : UInt32) : SolanaM Unit := do
  let count ← loadU64 ctx 144
  SolanaM.require (count < 16) 6042
  storeU64 ctx 144 (count+1)
  marshal session count id

theorem parts (ctx session a r : Ptr) (id : UInt32) :
    commit ctx session a r id = (candidate ctx session id >>= fun _ => notify ctx session a r) := by
  simp only [commit,candidate,notify,marshal,GovernRole.assoc,WideStep.branch,CreateInvoke.pureBind]

theorem lengthCheck (bound : n.toNat < 16) :
    103+4*(n+1) ≤ len ↔ 103+4*(n.toNat+1) ≤ len.toNat := by
  rw [UInt64.le_iff_toNat_le,UInt64.toNat_add,UInt64.toNat_mul,UInt64.toNat_add,UInt64.toNat_one,
    show (4:Ptr).toNat = 4 by rfl,show (103:Ptr).toNat = 103 by rfl]
  rw [Nat.mod_eq_of_lt (by omega : n.toNat+1 < 2^64),
    Nat.mod_eq_of_lt (by omega : 4*(n.toNat+1) < 2^64),Nat.mod_eq_of_lt (by omega)]

theorem stored (before : View len.toNat acc ls (x::xs))
    (op : AccountView.dataLen session s = .ok len s)
    (cap : (dataPtr session).toNat+len.toNat < 2^64)
    (data : Table s (dataPtr session+99) ls)
    (count : n.toNat = acc.markets.length) (small : acc.markets.length < 16)
    (add : fresh acc x) :
    let out := write len.toNat acc ls x
    ∃ t, marshal session n x.leg.market s = .ok () t ∧ Table t (dataPtr session+99) out ∧
      Written s t (dataPtr session+99) (out.length+1) := by
  have test := lengthCheck (len:=len) (n:=n) (by omega)
  rw [count] at test
  rw [marshal,bind op]
  by_cases room : 103+4*(acc.markets.length+1) ≤ len.toNat
  · have pos : (dataPtr session+99).toNat = (dataPtr session).toNat+99 :=
      u64_add_ofNat_toNat_noWrap (k:=99) (by omega)
    have complete := before.complete (by omega)
    have missing : x.leg.market.toNat ∉ ls := by rw [complete];exact add.2
    obtain ⟨v,step,out,changed⟩ := CrossDeficitInsert.added data (by rw [complete];omega)
      (by rwa [complete]) before.sorted missing
    dsimp only
    rw [write,ite_eq_left (And.intro add room),CrossDeficitHolds.length]
    rw [ite_eq_left (test.mpr room)]
    exact ⟨v,step,out,changed⟩
  · dsimp only
    rw [ite_eq_right (mt test.mp room),write,ite_eq_right (fun yes => room yes.2)]
    exact ⟨s,rfl,data,fun _ _ => rfl,rfl,rfl⟩

theorem full (n : Ptr) (size : s.readU64 (ctx+144) = n) (large : 16 ≤ n.toNat) :
    commit ctx session a r id s = .err 6042 s := by
  have no : ¬ n < 16 := mt UInt64.lt_iff_toNat_lt.mp (Nat.not_lt_of_le large)
  rw [commit,bind (RouteRule.wordLoad ..),size,decide_eq_false no]
  rfl

end Program.CrossDeficitStorage
