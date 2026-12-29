import BankReleaseLookup

namespace Program.BankReleaseRow
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open GovernCheck BankReleaseWire
variable {e : Governance.Env} {b : ReleaseRoute.Slots}

open BankReleaseTable
variable {a : Accounts}

open BankReleaseAdmission BankReleaseAuthority

open BankReleasePrefix
open BankWithdrawalTable (segment)
open BankWithdrawalSlot
variable {m : Nat} {ctx count cursor : Ptr}

open BankReleaseWitness BankReleaseAllocate

open BankReleaseBoot
variable {q : Ptr} {ip : Raw} {addr : RiskWire.Keys}

open BankReleaseWindow
variable {c : CashAccounts.Context} {tail : List Raw} {v : Portfolio.Row}

open BankReleaseSite
variable {name : Key} {raw : Raw}

open BankReleaseLookup

def Loaded (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (addr : RiskWire.Keys) (v : Portfolio.Row) :=
  BankReleaseLookup.load e (rows s p xs) (witnesses s p xs) addr = some v ∧ Portfolio.valid v = true

def Step (s t u : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (ctx : Ptr)
    (e : Governance.Env) (addr : RiskWire.Keys) (v : Portfolio.Row) :=
  CollectProgress.Step t u ctx (origin (pp p xs)) (ctx+160) e (source (rows s p xs))
    (book s p xs) (witnesses s p xs) [] addr CollectPortfolio.zero v

theorem checked (svc : Services s p xs len e keys) (ready : Ready s p xs len e keys)
    (start : Started s t p xs len ctx e) (space : 1336 ≤ s.stackSp.toNat)
    (hdr : BankReleaseLookup.Header s p xs keys addr)
    (ans : CollectSequence.Addresses t ctx (pp p xs+53) addr) :
    FundSpec.Spec t (Collect.prepare ctx (pp p xs+53) (ctx+160))
      (∃ v, Loaded s p xs e addr v)
      (fun u => ∃ v, Loaded s p xs e addr v ∧ Step s t u p xs ctx e addr v) := by
  have site := BankReleaseSite.site svc ready (c := source (rows s p xs)) start rfl
  have map := mapping svc.canonical ready.2.2.1 hdr ans
  have zero : CollectPortfolio.Bounded CollectPortfolio.zero 0 := ⟨by decide,by decide,by decide⟩
  have proof := CollectSlot.checked site (BankReleaseSite.space start space svc.top) map
    (by decide) zero (by decide)
  rw [BankReleaseWindow.slot] at proof
  apply FundSpec.Spec.map proof
  · exact exists_congr fun _ => (same svc ready).symm
  · rintro _ _ ⟨x,hx,step⟩
    exact ⟨x,(same svc ready).mp hx,step⟩

theorem leg (good : Loaded s p xs e addr v) : v.leg = Venue.Release.leg (rows s p xs).pos := by
  have hit := good.1
  simp [BankReleaseLookup.load,RiskWire.load,Option.bind_eq_some_iff,guard] at hit
  grind

theorem totals (good : Loaded s p xs e addr v) (step : Step s t u p xs ctx e addr v) :
    CollectAdmission.Totals u ctx [v] :=
  CollectPortfolio.admission (by simp) (by simp) (by simpa using good.2) step.sums

theorem frame (start : Started s t p xs len ctx e) (step : Step s t u p xs ctx e addr v) :
    Frame s u (1288 + (if v.leg.q = 0 then 0 else 48)) := by
  have dep := start.frame.level
  have level := step.level
  have eq := start.level
  have fixed := congrArg UInt64.toNat eq
  have top := s.stackSp.toNat_lt
  have beginRow : (ctx+160).toNat = ctx.toNat+160 :=
    u64_add_ofNat_toNat_noWrap (k := 160) (by omega)
  refine ⟨by omega,?_,step.trace.trans start.frame.trace⟩
  intro j ge
  exact (step.keep j (by omega) (by unfold inSpanNat;omega) (.inr (by omega))
    (.inr (by omega))).trans (start.frame.keep j ge)

end Program.BankReleaseRow
