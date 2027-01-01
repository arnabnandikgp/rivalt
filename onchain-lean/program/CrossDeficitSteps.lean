import CrossDeficitWalk
import CrossDeficitBalance
import CrossDeficitNotify
import CrossDeficitDiscount
import CrossDeficitTotals
import CrossDeficitCounters

namespace Program.CrossDeficitSteps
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

open CrossDeficitWalk (groups each)
open CrossDeficitWire (Slots)
open CrossDeficitAdmission (proceed)
variable {s t u : SvmState} {ctx n ma session k : Ptr} {q : Slots}

def start (q : Slots) (ctx n ma : Ptr) : SolanaM Ptr := do
  let clock ← stackAlloc 40
  Owner.check ((← getClock clock) == 0)
  PlacementMarkets.setup ctx q.domain q.pid q.first n clock
  let cash ← loadU64 ma 83
  CancelKeeperTotals.start (ctx+160) cash
  return cash

def eligible (ctx ma session cash : Ptr) : SolanaM Ptr := do
  SolanaM.require (cash <= 1000000000000000 && (← loadU64 ma 91) <= cash &&
    (← loadU64 ctx 16) == 0) 6027
  SolanaM.require (← Wide.sign (ctx+208)) 6033
  let prior := (← loadU32 (dataPtr session) 99).toUInt64
  SolanaM.require (prior <= 16) 6042
  return prior

def setup (ctx prior : Ptr) : SolanaM Unit := do
  storeU64 ctx 144 prior
  Wide.set (ctx+96) 0 0

def close (ctx ma session prior : Ptr) : SolanaM Unit := do
  let n ← loadU64 ctx 144
  SolanaM.require (n > prior) 6033
  Collect.finish ctx
  CrossDeficit.advance (dataPtr session) ma
  CrossDeficit.totals ctx
  CrossDeficit.signal (dataPtr session) ma (ctx+112) (ctx+128)
  Owner.check (n <= 16 && 103+4*n <= (← AccountView.dataLen session))

def body (q : Slots) (ctx n : Ptr) (k : Nat) : SolanaM Unit := do
  let ma := dataPtr q.margin
  let cash ← start q ctx n ma
  each (CrossDeficitPortfolio.visit ctx ma) 0 k
  let prior ← eligible ctx ma q.session cash
  setup ctx prior
  each (CrossDeficitHold.visit ctx ma q.session) 0 k
  close ctx ma q.session prior

theorem parts (q : Slots) (n ctx k : Ptr) (small : k.toNat ≤ 16) :
    proceed q n (ctx,k) = body q ctx n k.toNat := by
  rw [body,← CrossDeficitWalk.run _ _ small,← CrossDeficitWalk.run _ _ small]
  simp only [proceed,start,eligible,setup,close,groups,CrossDeficit.record,GovernRole.assoc,
    CreateInvoke.pureBind]
  rfl

end Program.CrossDeficitSteps
