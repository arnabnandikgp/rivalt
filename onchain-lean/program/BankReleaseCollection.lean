import BankReleaseCharge

namespace Program.BankReleaseCollection
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseBoot BankReleaseSite
open BankReleasePrepare BankReleaseMember BankReleaseClass BankReleaseWitness BankReleaseCarry
open BankReleasePrevious BankReleaseAt BankReleaseSnapshot BankReleaseNewVisit BankReleaseArrive
open BankReleaseFunded TickMemberRead
open scoped Classical
variable {ctx left right : Ptr} {e : Governance.Env} {addr : RiskWire.Keys} {v : Portfolio.Row}
    {a : Accounts} {z fin : SvmState} {depth : Nat} {tail : List Raw} {visits : List Key}

open BankReleaseFrame
open WideMemory (value)
variable {lp : Ptr} {vault : Ptr}

open BankReleaseRegisters
open BankWithdrawalTable (segment)
open CollectPoolLocator (Located)
variable {m : Nat} {name : Key} {raw : Raw}

open BankReleaseLocator (ledger)
open CollectView (View)
variable {priorKey page : Key} {acc oldAcc : Ptr} {oldRaw : Raw} {mid dst : SvmState}

open BankReleaseCursor
open Portfolio CollectCharge

open BankReleaseDebit
variable {q : Ptr}

open BankReleaseCharge

/-- There is no vault account in a release instruction. The initial
backing premise uses a witness for the vault balance. The active, fee
and settlement allocations themselves come from the signed ledger. -/
structure Service (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys) : Prop
    extends RuntimePages s p xs len e keys addr where
  stack : 3216 ≤ s.stackSp.toNat
  funded : Ready s p xs len e keys → ∃ vault, Custody.backed (funds (rows s p xs) vault) = true
  settlement : ∀ t u z fin ctx v left right,
    Start s t u z fin p xs len ctx e keys addr v left right → 0 < due v →
    CollectShard.Derived fin ctx (pp p xs+53) addr.settlement

variable (h : Service s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
include h start

theorem room : 1312 < fin.stackSp.toNat := by
  have space := h.stack
  have level := (BankReleaseFrame.bounds h.toRuntimePages start).2.2.2
  omega

theorem pool (pos : 0 < due v) (tab : View fin ctx (witnesses s p xs) visits)
    (sel : RiskWire.lookup (witnesses s p xs) addr.settlement = some raw)
    (hit : Collect.shard ctx (pp p xs+53) fin = .ok q post) :
    q = BankReleaseLocator.ptr p xs keys addr.settlement := by
  have stack := room h start
  exact CollectPoolLocator.resolve tab (BankReleaseCursor.located h.toRuntimePages start)
    (by omega) (h.settlement _ _ _ _ _ _ _ _ start pos) sel hit

theorem charged (pos : 0 < due v) (tab : View fin ctx (witnesses s p xs) visits) :
    ∃ f, ReleasePool.Input fin ctx (pp p xs) (ctx+160) (ledger p xs) e
      (rows s p xs).domain.account.key (rows s p xs).pos (witnesses s p xs) addr visits v f := by
  have stack := room h start
  obtain ⟨vault,backed⟩ := h.funded start.ready
  refine ⟨funds (rows s p xs) vault,BankReleaseCharge.before h.toRuntimePages start
    (by omega) backed pos,tab,links h.toRuntimePages start,h.settlement _ _ _ _ _ _ _ _ start pos,?_,?_⟩
  · intro raw sel
    exact BankReleaseLookup.width h.canonical start.ready.2.2.1 (h.header start.ready).settlement sel
  · intro raw q post sel hit
    rw [pool h start pos tab sel hit]
    exact BankReleaseLocator.afterLedger h.toRuntimePages start sel

theorem ready (tab : View fin ctx (witnesses s p xs) (ReleaseCollectRow.riskKeys addr visits)) :
    ReleaseCollectRow.Ready fin ctx (pp p xs) (ctx+160) (ledger p xs) e
      (rows s p xs).domain.account.key (rows s p xs).pos (rows s p xs).ledger
      (witnesses s p xs) addr visits v := by
  obtain ⟨_,_,im,sz,_⟩ := BankReleaseDebit.position h.toRuntimePages start
  refine ⟨im,sz,?_⟩
  by_cases zero : due v = 0
  · exact .inl (BankReleaseCharge.free h.toRuntimePages start zero tab)
  · exact .inr (charged h start (by
      have := (CollectContribution.bounds start.pass.prep.loaded.2).1
      omega) tab)

end Program.BankReleaseCollection
