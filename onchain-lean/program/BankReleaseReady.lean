import BankReleasePlacement

namespace Program.BankReleaseReady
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

open BankReleaseCollection (Service)
open ReleaseBranch (Mode)
variable {mode : Mode}

open BankReleasePlacement
open ReleaseReorder (different)
open TickPath (Site)
variable {src dest : Site} {cap : Ptr}

abbrev planAt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (addr : RiskWire.Keys) (v : Portfolio.Row) (left : Ptr) :=
  (request s p xs e addr v).plan left

abbrev Input (s fin : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len ctx : Ptr)
    (e : Governance.Env) (addr : RiskWire.Keys) (v : Portfolio.Row) (left : Ptr) (mode : Mode) :=
  let a := rows s p xs
  ReleaseFlow.Input fin (layout p xs len) ctx (planAt s p xs e addr v left) mode
    a.owner a.margin a.pos a.ledger addr v

structure Members (s fin : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len ctx : Ptr)
    (e : Governance.Env) (addr : RiskWire.Keys) (v : Portfolio.Row) (left : Ptr) (mode : Mode) : Prop where
  data : mode.Input fin (layout p xs len) ctx (planAt s p xs e addr v left)
  visited : View fin ctx (witnesses s p xs) (ReleaseCollectRow.riskKeys addr (ReleaseReorder.names mode))
  distinct : different addr.settlement mode

theorem metadata (ready : Ready s p xs len e keys) (ok : Allowed (rows s p xs) v) :
    let a := rows s p xs
    let z := planAt s p xs e addr v left
    TickRule.Metadata a.risk a.exec z.x z.y z.orders ∧ key a.exec 42 = a.domain.account.key ∧
      key a.margin 42 = a.owner.account.key := by
  intro a z
  have eligible := BankReleaseAuthority.spec.mpr ready.2.2.2.2
  have risk := eligible.2.2.2.2.2.1
  have same := risk.2.2.2.2.2.1
  have idx := ready.2.2.2.2.2
  refine ⟨⟨rfl,idx.1,same.trans risk.2.1.1.symm,BankReleaseVisit.linked ready,idx.2.2,?_⟩,
    same,eligible.2.2.1.2.2.1⟩
  change (byte (rows s p xs).exec 81 == 2) = orders (rows s p xs).pos
  rw [← ok.2.2.1]
  cases orders (rows s p xs).pos <;> by_cases zero : v.leg.q = 0 <;> simp [TickMemberTag.tag,zero]

variable (h : BankReleaseCollection.Service s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
include h start

theorem build (members : Members s fin p xs len ctx e addr v left mode)
    (sep : ∀ raw, RiskWire.lookup (witnesses s p xs) addr.settlement = some raw →
      ReleaseFlow.clear (BankReleaseLocator.ptr p xs keys addr.settlement) mode) :
    Input s fin p xs len ctx e addr v left mode := by
  have hw := place h start
  have hi := BankReleaseCollection.room h start
  have cost : mode.cost ≤ 704 := by cases mode <;> simp [ReleaseBranch.Mode.cost]
  have owner := (metadata (addr := addr) (left := left) start.ready start.pass.allowed).2.2
  refine ⟨BankReleaseCollection.ready h start members.visited,members.data,
    BankReleasePlacement.cash h start,headers h start,owner,by omega,
    (BankReleaseFrame.bounds h.toRuntimePages start).1,hw.scratch,hw.record,hw.ledger,
    hw.capLo,hw.capHi,members.distinct,?_⟩
  intro pos raw q w sel hit
  have eq := BankReleaseCollection.pool h start pos members.visited sel hit
  subst q
  exact sep _ sel

end Program.BankReleaseReady
