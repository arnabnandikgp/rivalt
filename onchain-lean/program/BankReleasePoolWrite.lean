import BankReleaseFixed

namespace Program.BankReleasePoolWrite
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

open BankReleaseFixed (Outside Unchanged Post)
open CollectShardHost (updated)

/-- Report the selected serialized settlement slot, even in a tail
where unrelated data may contain a second copy of a record. -/
def Pool (post : SvmState) (tail : List Raw) (addr : RiskWire.Keys) (v : Portfolio.Row)
    (out : Cross.Stage) (q : Ptr) :=
  if due v = 0 then RiskWire.lookup out.remaining addr.settlement = RiskWire.lookup tail addr.settlement
  else ∃ raw k, RiskWire.lookup tail addr.settlement = some raw ∧
    RiskWire.lookup out.remaining addr.settlement =
      some {raw with data := updated raw (ReleasePayment.credit v) k} ∧
    BytesAt post q (updated raw (ReleasePayment.credit v) k)

open ReleaseReorder (migrated)
variable {b : ReleaseRoute.Slots} {n : Ptr} {o m ip l : Raw} {plan : ReleaseBranch.Plan}

theorem selected (input : ReleaseFlow.Input fin b ctx plan mode o m ip l addr v)
    (result : ReleaseFlowTail.Post fin post b ctx n left right plan mode o m ip l addr v change out seq rev cashOut)
    (atPtr : 0 < due v → ∀ raw ptr w, RiskWire.lookup plan.xs addr.settlement = some raw →
      Collect.shard ctx (AccountView.dataPtr b.pos+53) fin = .ok ptr w → ptr = q) :
    Pool post plan.xs addr v out q := by
  obtain ⟨w,row,last⟩ := result.progress
  have same := (ReleaseReorder.order input.members input.distinct last.migration).2
  have low := input.scratch
  have first := input.headers.firstEnd
  have mid := input.cash.sep
  have orderRec := input.record
  have led := input.ledger
  have prev := row
  unfold Pool
  rcases row.effects with ⟨zero,rfl,_⟩ | ⟨pos,raw,k,acc,sel,_,⟨t,hit⟩,ord,rfl,data,_⟩
  · rw [ite_eq_left zero];exact same
  · have away := input.separate pos raw _ t sel hit
    have eq := atPtr pos raw _ t sel hit
    subst q
    rw [ite_eq_right (by omega)]
    refine ⟨raw,k,sel,?_,FundEvent.move data ?_⟩
    · rw [ReleaseFlowBank.lookup]
      simp [migrated,same,sel,(RiskWire.lookup_bound sel).2]
    · intro j ge lt
      have len : (updated raw (ReleasePayment.credit v) k).length ≤ 88 := by
        simp only [CollectShardHost.updated,Wire.put,List.length_append,List.length_take,Wire.width,List.length_drop]
        have sz : raw.data.length = 88 := by
          rcases input.row.branch with no | ⟨_,paid⟩
          · have := no.empty;omega
          · exact paid.size _ sel
        omega
      exact ReleaseFlowWrite.keep input prev last j (by omega)
        (ReleaseFlowBank.outside input away ge (by omega)) (by unfold inSpanNat;omega)
        (by unfold inSpanNat;omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)

variable (h : BankReleaseCollection.Service s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
include h start

theorem pool (input : BankReleaseReady.Input s fin p xs len ctx e addr v left mode)
    (result : Post s fin post p xs len ctx e addr v left right mode change out seq rev cashOut) :
    Pool post (witnesses s p xs) addr v out (BankReleaseLocator.ptr p xs keys addr.settlement) := by
  refine selected input result ?_
  intro pos raw ptr w sel hit
  exact BankReleaseCollection.pool h start pos (BankReleaseFixed.table input pos) sel hit

end Program.BankReleasePoolWrite
