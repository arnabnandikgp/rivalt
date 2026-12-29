import BankRevisionRule

namespace Program.BankRevision
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable Governance GovernCheck
variable {e : Governance.Env}
open BankAuthority
open BankRetain BankRegion BankWidth OwnerEvents
variable {x y z : Raw} {event : Bytes} {writes : Nat → Prop}
open BankGovern
open BankGovernPost

theorem revised (h : BankRisk.Risk s p xs len e) (ok : Govern.entry p s = .ok () t) :
    ∃ event,
      revise e.clock.slot (row s p xs 3) (row s p xs 4) (row s p xs 5)
        (OwnerMove.amount (GovernArgs.arguments (message s p xs len))) (read (GovernArgs.arguments (message s p xs len)) 16 2) =
      some ⟨row t p xs 3,row t p xs 4,row t p xs 5,event⟩ ∧
      traceOf t = traceOf (OwnerTriple.logged s [event]) := by
  obtain ⟨g,c,d,logs,rule,trace⟩ := post (BankGovernRisk.maintenance h) ok (by rw [h.count];decide)
  rw [six h.count,six h.count,g,c,d] at rule
  obtain ⟨ev,rfl,change⟩ := BankRevisionRule.change rule
  exact ⟨ev,change,trace⟩

theorem counters (h : BankRisk.Risk s p xs len e) (ok : Govern.entry p s = .ok () t) :
    (word (row t p xs 4) 42).toNat = (OwnerMove.amount (GovernArgs.arguments (message s p xs len))).toNat + 1 ∧
    word (row t p xs 5) 169 = word (row t p xs 4) 42 ∧
    word (row s p xs 5) 169 ≠ word (row t p xs 4) 42 ∧
    (word (row t p xs 5) 230).toNat = (word (row s p xs 5) 230).toNat + 1 ∧
    read (row t p xs 3).data 81 2 = read (GovernArgs.arguments (message s p xs len)) 16 2 ∧
    read (row t p xs 5).data 179 2 = read (GovernArgs.arguments (message s p xs len)) 16 2 ∧
    read (row t p xs 5).data 181 49 = read (row s p xs 5).data 181 49 ∧
    read (row t p xs 5).data 238 5 = read (row s p xs 5).data 238 5 := by
  obtain ⟨_,update,_⟩ := revised h ok
  have link := BankRisk.link h
  have result := revisionReadback update link.shared.ms link.shared.ss link.size
  exact result

theorem staleReport (h : BankRisk.Risk s p xs len e) (ok : Govern.entry p s = .ok () t)
    (current : Env) (r b f x : Raw) (report : Bytes) :
    FundingWire.dispatch current report
      [r,row t p xs 2,row t p xs 3,row t p xs 4,b,row s p xs 5,f,x] = none :=
  RoleUse.stale (counters h ok).2.2.1 _ _ _ _ _ _ _

theorem staleRead (h : BankRisk.Risk s p xs len e) (ok : Govern.entry p s = .ok () t)
    {r : Runtime} {now : RiskWire.Clock} {dom : Key} {as : List Raw}
    {keys : RiskWire.Keys} {mid : UInt32} {leg : Rivalt.Risk.Leg}
    (stateFound : ∀ v ∈ as, v.account.key = keys.state → v = row t p xs 4)
    (riskFound : ∀ v ∈ as, v.account.key = keys.risk → v = row s p xs 5) :
    RiskWire.load r now dom as keys mid leg = none :=
  staleRefused stateFound riskFound (counters h ok).2.2.1

end Program.BankRevision
