import BankGovernRisk
import Venue.RoleUse

namespace Program.BankGovernPost
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable Governance GovernCheck
variable {e : Governance.Env}
open BankAuthority
open BankRetain BankRegion BankWidth OwnerEvents
variable {x y z : Raw} {event : Bytes} {writes : Nat → Prop}
open BankGovern

/-! Bind later reader checks to actual post-state data, independently
of any account list supplied by the host. -/
theorem post (agree : Result s p xs len e (Govern.entry p s))
    (ok : Govern.entry p s = .ok () t) (many : 3 ≤ xs.length) :
    row t p xs 0 = row s p xs 0 ∧ row t p xs 1 = row s p xs 1 ∧ row t p xs 2 = row s p xs 2 ∧
    ∃ logs, GovernContract.Contract e (GovernArgs.arguments (message s p xs len)) (records s p xs) (records t p xs,logs) ∧
      traceOf t = traceOf (OwnerTriple.logged s logs) := by
  rw [ok] at agree
  obtain ⟨g,c,d⟩ := inputs agree.1 many
  obtain ⟨logs,host,trace⟩ := agree.2
  exact ⟨g,c,d,logs,(GovernContract.all ..).mp host,trace⟩

theorem updated (h : BankAccess.Role s p xs len e) (ok : Govern.entry p s = .ok () t) :
    GovernContract.Contract e ((message s p xs len).take 16)
      [row s p xs 0,row s p xs 1,row s p xs 2,row s p xs 3]
      ([row s p xs 0,row s p xs 1,row s p xs 2,row t p xs 3],[]) := by
  obtain ⟨g,c,d,logs,rule,_⟩ := post (BankGovernRole.role h) ok (by rw [h.count];decide)
  have payload : GovernArgs.arguments (message s p xs len) = (message s p xs len).take 16 := by
    unfold GovernArgs.arguments
    rw [h.tag]
    rfl
  rw [payload,four h.count,four h.count,g,c,d] at rule
  have eq := ((GovernRenew.request (BankAccess.link h) _).mp rule).2.2
  have nil : logs = [] := congrArg Prod.snd eq
  rw [nil] at rule
  exact rule

theorem revoked (h : BankAccess.Role s p xs len e) (ok : Govern.entry p s = .ok () t)
    (current : Env) (expired : RiskWire.signed ((message s p xs len).take 16) 8 8 = 0 ∨
      RiskWire.signed ((message s p xs len).take 16) 8 8 ≤ current.clock.time)
    (r m st a f x : Raw) (report : Bytes) :
    FundingWire.dispatch current report [r,row s p xs 2,m,st,row t p xs 3,a,f,x] = none :=
  RoleUse.refused (updated h ok) expired r m st a f x report

theorem reporter (h : BankAccess.Role s p xs len e) (ok : Govern.entry p s = .ok () t)
    {current : Env} {r m st a f x : Raw} {report : Bytes} {out : Raw × Bytes}
    (use : FundingWire.sample current r m st (row t p xs 3) a f x report = some out) :
    let expiry := RiskWire.signed ((message s p xs len).take 16) 8 8
    r.signer ∧ key (row t p xs 3) 42 = r.account.key ∧ field (row t p xs 3) 74 4 = field m 42 4 ∧
    byte (row t p xs 3) 78 = 1 ∧ expiry ≠ 0 ∧ current.clock.time < expiry ∧ word a 169 = word st 42 :=
  RoleUse.atUse (updated h ok) use

end Program.BankGovernPost
