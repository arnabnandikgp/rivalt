import BankReleaseNoPage

namespace Program.BankReleaseFixed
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

open BankReleaseReady (Members planAt)

open BankReleaseRun (units)
variable {change : Venue.Tick.Change} {out : Cross.Stage} {seq rev : Ptr} {cashOut : Raw}

def Outside (p : Ptr) (xs : List SerializedAccSpec) (keys : Nat → Key)
    (addr : RiskWire.Keys) (v : Portfolio.Row) (mode : Mode) (j : Ptr) :=
  mode.outside j ∧ ¬ inSpanNat (recAt p xs) 124 j ∧ ¬ inSpanNat (margin p xs) 1698 j ∧
  ¬ inSpanNat (pp p xs) 157 j ∧ ¬ inSpanNat (ledger p xs) 76 j ∧
  (0 < due v → let q := BankReleaseLocator.ptr p xs keys addr.settlement
               j.toNat < q.toNat+48 ∨ q.toNat+88 ≤ j.toNat)

def Unchanged (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (keys : Nat → Key)
    (addr : RiskWire.Keys) (v : Portfolio.Row) (mode : Mode) :=
  ∀ j : Ptr, ACC_MEM_LO.toNat ≤ j.toNat → Outside p xs keys addr v mode j → post.mem j = s.mem j

abbrev Post (s fin post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len ctx : Ptr)
    (e : Governance.Env) (addr : RiskWire.Keys) (v : Portfolio.Row) (left right : Ptr) (mode : Mode)
    (change : Venue.Tick.Change) (out : Cross.Stage) (seq rev : Ptr) (cashOut : Raw) :=
  let a := rows s p xs
  ReleaseFlowTail.Post fin post (layout p xs len) ctx (units s p xs len) left right
    (planAt s p xs e addr v left) mode a.owner a.margin a.pos a.ledger addr v change out seq rev cashOut

variable (h : BankReleaseCollection.Service s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
include h start

variable (input : BankReleaseReady.Input s fin p xs len ctx e addr v left mode)
    (result : Post s fin post p xs len ctx e addr v left right mode change out seq rev cashOut)
include input result

omit h start result in
theorem table (pos : 0 < due v) :
    View fin ctx (witnesses s p xs) (ReleaseCollectRow.riskKeys addr (ReleaseReorder.names mode)) := by
  rcases input.row.branch with free|⟨_,paid⟩
  · have zero := free.empty;omega
  · exact paid.table

theorem fixed : Unchanged s post p xs keys addr v mode := by
  intro j ge ex
  obtain ⟨page,record,ma,ip,cash,pool⟩ := ex
  have hi := BankReleaseOldView.top h.toPrevious start.pass.prep
  have above : ctx.toNat+432 ≤ j.toNat := Nat.le_trans hi ge
  obtain ⟨w,row,last⟩ := result.progress
  refine (ReleaseFlowWrite.keep input row last j above page record ma ip cash).trans
    (Eq.trans ?_ (BankWithdrawalSlot.stable h.wire (bank h.toRuntimePages start) j ge))
  rcases row.effects with ⟨_,_,keep⟩ | ⟨pos,raw,_,acc,sel,_,⟨m,hit⟩,_,_,_,keep⟩
  · exact keep j ip
  · have pos' : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k := 160) (by omega)
    have dest := BankReleaseCollection.pool h start pos (table input pos) sel hit
    apply keep j (by omega) ip
    · change CollectLedgerFrame.Outside (ledger p xs) j
      unfold CollectLedgerFrame.Outside
      unfold inSpanNat at cash
      omega
    · rw [dest];exact pool pos

end Program.BankReleaseFixed
