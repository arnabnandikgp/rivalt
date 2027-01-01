import BackstopReleaseTransition
import BackstopExitEvent

namespace Program.BackstopReleaseEvents
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open Governance (asBytes field)
open LaneEndRule (State settle room)
open LaneEndWitness (Extra)
open BackstopReleaseRule
variable {f : Fixed} {z : Extra} {y : State} {slot : UInt64}
open BackstopReleaseRoute (Slots slots)
open BackstopReleasePair (first second allowance retire returned capOut posOut)
open BackstopReleaseUpdate (fewer)
open LaneEndFrame (At)
open LaneEndWire (set writeMargin writePos writeBudget)
open LaneEndFunding (credited drained Funded)
open LaneEndSerialize (emptyCash)
open LaneEndCarry (result)
open LaneEndCredit (Ledger pay)
open OwnerDual (Both)
open CollectSequence (bind)
variable {q : Slots} {ma ca ip bu : Raw} {paid : Ledger}
open BackstopReleaseFrame (Layout Data Outside Effect Revised close preserve update)
open BackstopReleaseTransition (transition After Changed)
open LaneEndMovementFields (record)
open FundBuffer (Source)
open LaneEndBudgetFields (marginPrefix)
open LaneEndRule (decision checked changed)

structure Ready (s : SvmState) (q : Slots) (f : Fixed) (y : State) : Prop where
  room : 480 < s.stackSp.toNat
  under : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  aligned : s.stackSp.toNat % 8 = 0
  distinct : q.m ≠ q.p
  ms : f.margin.raw.data.length = 1698
  ps : f.position.raw.data.length = 157
  afterM : (writeMargin f.margin.raw y).data.length = 1698
  afterC : 127 ≤ (writeCap f.capacity.raw y).data.length
  actor : Source s (keyPtr q.m) (asBytes f.margin.raw.account.key)
  who : Source s (keyPtr q.c) (asBytes f.capacity.raw.account.key)
  position : Source s (keyPtr q.p) (asBytes f.position.raw.account.key)
  margin : Source s (dataPtr q.m) (writeMargin f.margin.raw y).data
  cap : Source s (dataPtr q.c) (writeCap f.capacity.raw y).data
  account : Source s (dataPtr q.p) (writePos f.position.raw y).data

variable (ok : settle (state f z) false = some y) (h : Ready s q f y)
include ok in
theorem bound : y.money.root < 2^64 := by
  obtain ⟨_,_,_,z,rfl⟩ := decision.mp ok
  have g := (LaneEndMoney.decision.mp z).1
  simp only [LaneEndMoney.ready,Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq,decide_eq_true_eq] at g
  rw [changed]
  simp only [(LaneEndMoney.conserved z).2.1]
  rcases g.2 with ⟨a,c⟩|h
  · rw [a,c,Nat.add_zero]
    exact OwnerDelegate.readBound f.margin.raw.data 83 8
  · exact Nat.lt_of_le_of_lt h (by decide)

include ok in
theorem values (sz : f.margin.raw.data.length = 1698) :
    read (writeMargin f.margin.raw y).data 101 8 = y.marginSeq ∧
    read (writeMargin f.margin.raw y).data 83 8 = y.money.root := by
  have a : 83+8 ≤ f.margin.raw.data.length := by omega
  have h : 99+2 ≤ (set f.margin.raw 83 8 y.money.root).data.length := by rw [LaneEndField.len a];omega
  have c : 101+8 ≤ (set (set f.margin.raw 83 8 y.money.root) 99 2 y.children).data.length :=
    by rw [LaneEndField.len h,LaneEndField.len a];omega
  rw [writeMargin,LaneEndField.store c (checked ok).2.2.2.1,LaneEndField.same c (.inl (by decide)),
    LaneEndField.same h (.inl (by decide)),LaneEndField.store a (bound ok)]
  exact ⟨rfl,rfl⟩

include h ok

theorem movement : OwnerEmit.Inputs s q.m q.p q.m 2
    (record s.slot f.margin.raw f.position.raw (state f z) y) := by
  have room := h.room
  have sz := h.afterM
  obtain ⟨rev,cash⟩ := values ok h.ms
  obtain ⟨ps,empty,_,_⟩ := LaneEndField.cleared h.ps (LaneEndEffect.capital ok).2.2.1 (LaneEndEffect.capital ok).2.2.2.1
  have unchanged (i : Nat) (endAt : i+32 ≤ 83) :
      Address.Stored s (dataPtr q.m+UInt64.ofNat i) (key f.margin.raw i) := by
    have keyEq : key (writeMargin f.margin.raw y) i = key f.margin.raw i := by rw [key,key,marginPrefix h.ms y endAt]
    rw [← keyEq]
    exact LaneEndMovementFields.identity h.margin (by omega)
  refine ⟨⟨by omega,h.under,h.aligned⟩,rfl,rfl,rfl,unchanged 10 (by decide),unchanged 42 (by decide),
    ⟨h.position.above,h.position.image⟩,⟨h.actor.above,h.actor.image⟩,
    LaneEndMovementFields.word (i:=101) h.margin (by omega) rev,?_,?_⟩
  · have atPos : OwnerEmit.cashAt q.m q.p 2 = dataPtr q.p+45 := by
      simp [OwnerEmit.cashAt,h.distinct]
    rw [atPos]
    exact LaneEndMovementFields.word (i:=45) h.account (by omega) empty
  · have atMargin : OwnerEmit.cashAt q.m q.m 2 = dataPtr q.m+83 := by simp [OwnerEmit.cashAt]
    rw [atMargin]
    exact LaneEndMovementFields.word (i:=83) h.margin (by omega) cash



end Program.BackstopReleaseEvents
