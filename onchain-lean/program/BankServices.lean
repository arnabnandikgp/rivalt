import BankContractBody

namespace Program.BankServices
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open GovernInput BankTable
variable {u v : SvmState} {q pid width tag code : Ptr} {used : Nat} {e : Governance.Env}
open BankObserved
open OwnerScratch OwnerEvents GovernLookup
open BankParents
open BankBody BankAdminCount
open BankOriginal BankAuthority
open GovernCheck Governance

/-! Match the host witnesses to the address service. These are
equivalences of results and do not require a successful lookup. -/
structure Lookups (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) : Prop where
  protocol : Derives e (row s p xs 1) [[99,102,103]]
    (protocolResult s (accPtr p xs 1) (OwnerPair.program p xs len))
  domain : ∀ t, protocolKey (accPtr p xs 1) (OwnerPair.program p xs len) s = .ok () t →
    Derives e (row s p xs 2) [[100,111,109,97,105,110],field (row s p xs 2) 10 2]
      (domainResult t (accPtr p xs 2) (OwnerPair.program p xs len))
  role : xs.length = 4 → 16 ≤ len → ∀ t, root p xs len s = .ok () t →
    Derives e (row s p xs 3) (GovernAccess.seeds (row s p xs 2) (row s p xs 3))
      (roleResult t (accPtr p xs 2) (accPtr p xs 3) (OwnerPair.program p xs len))
  market : 5 ≤ xs.length → ∀ t, root p xs len s = .ok () t →
    Derives e (row s p xs 3) [[109,97,114,107,101,116],field (row s p xs 3) 42 4]
      (marketResult t (accPtr p xs 3) (OwnerPair.program p xs len))
  state : 5 ≤ xs.length → ∀ t u, root p xs len s = .ok () t →
    marketKey (accPtr p xs 3) (OwnerPair.program p xs len) t = .ok () u →
    Derives e (row s p xs 4) [[109,115,116,97,116,101],field (row s p xs 3) 42 4]
      (GovernMarket.stateResult u (t.stackSp-88) (accPtr p xs 4) (OwnerPair.program p xs len))
  risk : xs.length = 6 → 18 ≤ len → ∀ u, GovernGate.admitted s p xs len u →
    Derives e (row s p xs 5) (GovernRisk.seeds (row s p xs 2) (row s p xs 3))
      (riskResult u (accPtr p xs 2) (accPtr p xs 3) (accPtr p xs 5) (OwnerPair.program p xs len))

structure RuntimeInput (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) : Prop where
  serialized : BankObserved.Input s p xs len
  id : BankWire.program s p xs len = e.runtime.clearing
  data : ∀ i, i < xs.length → (descriptor xs i).isDup = false →
    (descriptor xs i).owner = receiver s p xs len → (descriptor xs i).isExecutable = 0
  room : 504 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  slot : s.slot.toNat = e.clock.slot
  now : s.unixTimestamp.toBitVec.toInt = e.clock.time
  service : Body xs (receiver s p xs len) → Lookups s p xs len e

end Program.BankServices
