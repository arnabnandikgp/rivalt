import BankReleaseRemain

namespace Program.BankReleasePaid
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseBoot BankReleaseSite
open BankReleasePrepare TickMemberRead
variable {ctx width n : Ptr} {e : Governance.Env} {addr : RiskWire.Keys}
    {v : Portfolio.Row} {a : Accounts} {b : ReleaseRoute.Slots} {z : SvmState}

open BankReleaseMember TickMemberTag

open BankReleaseClass
open scoped Classical
variable {left : Ptr}

variable {depth : Nat} {tail : List Raw} {visits : List Key} {rec : Ptr}

open BankReleaseCarry

open BankReleaseWitness
open TickOldCell (saved)
open TickLocationImage (locationBytes)
variable {page : Key}

open BankReleaseLive

open BankReleaseVisit
variable {raw : Raw} {right : Ptr}

open BankReleaseLocation
variable {w' : SvmState}

open BankReleasePrior
open BankReleaseAfter

open BankReleasePrevious
open BankReleaseRun (units)
open BankReleaseOff (Funded Payment)

open BankReleaseAt
open ReleaseRequest (Book Resolved)
variable {acc : Ptr} {y' : SvmState}

open BankReleaseSnapshot
variable {mid dst : SvmState}

open BankReleaseOldView
open ReleaseNext (build loc onPage)
variable {req : Book}

open BankReleaseUpdated
variable {priorKey : Key}

open BankReleaseNewVisit
variable {dest : Venue.Tick.Location} {ptr : Ptr}

open BankReleaseLanding
variable {oldRaw : Raw} {oldAcc : Ptr}

open BankReleaseArrive

open BankReleaseRemain

def Gate (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (addr : RiskWire.Keys) (v : Portfolio.Row) (left right : Ptr) :=
  Payment s p xs len v left right ∧ TickAfter.held (rows s p xs).pos = true ∧
    Destination s p xs e addr v left ∧ word (rows s p xs).exec 108 ≠ 0xffffffffffffffff

variable (h : RuntimePages s p xs len e keys addr)
    (ready : Ready s p xs len e keys) (pass : Through s t u z p xs len ctx e addr v)
include h ready pass

theorem required (pay : Payment s p xs len v left right)
    (op : ReleaseBalance.after (layout p xs len) ctx left z = .ok () y') :
    Gate s p xs len e addr v left right := by
  have data := BankReleaseSnapshot.input h.toPrevious ready pass
  have held := ((TickAfter.decision data.data).mp op).1
  have dst := BankReleaseArrive.required h ready pass op
  have dh := BankReleaseArrive.sufficient h ready pass dst
  have ans := resolved ready pass.prep.loaded pass.allowed (h.derived ready)
  obtain ⟨_,step⟩ := ReleaseArrival.next ans data (n := units s p xs len)
    (left := left) (right := right) pay held dh
  have ok := step.op
  rw [op] at ok
  refine ⟨pay,held,dst,?_⟩
  intro full
  change word (request s p xs e addr v).record 108 = 0xffffffffffffffff at full
  rw [ite_eq_left full] at ok;contradiction

theorem sufficient (ok : Gate s p xs len e addr v left right) :
    ∃ y, ReleaseBalance.after (layout p xs len) ctx left z = .ok () y := by
  obtain ⟨pay,held,dst,free⟩ := ok
  have data := BankReleaseSnapshot.input h.toPrevious ready pass
  have dh := BankReleaseArrive.sufficient h ready pass dst
  have ans := resolved ready pass.prep.loaded pass.allowed (h.derived ready)
  obtain ⟨y,step⟩ := ReleaseArrival.next ans data (n := units s p xs len)
    (left := left) (right := right) pay held dh
  change word (request s p xs e addr v).record 108 ≠ 0xffffffffffffffff at free
  exact ⟨y,by rw [step.op,ite_eq_right free]⟩

theorem payment :
    (∃ y, ReleaseRoute.pay (layout p xs len) ctx (units s p xs len) t = .ok (left,right) y) ↔
      Gate s p xs len e addr v left right := by
  have im := BankReleaseRemain.inputs h ready pass
  constructor
  · rintro ⟨_,op⟩
    obtain ⟨paid,done⟩ := (ReleaseBalance.agrees im).mp op
    exact required h ready pass paid done
  · intro ok
    obtain ⟨y,done⟩ := sufficient h ready pass ok
    exact ⟨y,(ReleaseBalance.agrees im).mpr ⟨ok.1,done⟩⟩

theorem entry :
    ReleaseSigned.entry p s = .ok () post ↔
      ∃ left right y, Gate s p xs len e addr v left right ∧
        ReleaseBalance.after (layout p xs len) ctx left z = .ok () y ∧
        ReleaseRoute.tail (layout p xs len) ctx (units s p xs len) left right y = .ok () post := by
  have im := BankReleaseRemain.inputs h ready pass
  rw [(boundary h.toProfile ready).2,ReleaseRoute.execute,CollectSequence.bind pass.prep.started,bind_ok_iff]
  constructor
  · rintro ⟨⟨l,r⟩,y,paid,last⟩
    obtain ⟨yes,next⟩ := (ReleaseBalance.agrees im).mp paid
    exact ⟨l,r,y,required h ready pass yes next,next,last⟩
  · rintro ⟨l,r,y,yes,next,last⟩
    exact ⟨(l,r),y,(ReleaseBalance.agrees im).mpr ⟨yes.1,next⟩,last⟩

end Program.BankReleasePaid
