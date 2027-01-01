import BackstopReleasePosted
import LaneEndCharge

namespace Program.BackstopReleaseCharge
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
open BackstopReleaseEvents (Ready)
open BackstopReleaseFinish (finalEvents emit)
open OwnerScratch (keepInput)
open BackstopReleaseTail (Setup Commit)
open BackstopReleaseRoute (remaining release)
open GovernInput (Frame keyAfter compose below)
open BankTable (record)
open BankWire (message)
open LaneEndBankRows (ptr)
open LaneEndLookup (tail)
variable {i j used : Nat} {row cash : Raw} {atoms : Ptr} {op : SolanaM Unit}
open BackstopReleasePrefix (Prefix layout setup data image apart)
open LaneEndMoney (credit)
open LaneEndCarry (Terms amount finalize)
open LaneEndAfterPay (allows pending Denied)
open LaneEndCounter (fits fail)
open LaneEndSelect (ownerOnly funded)
open LaneEndLedger (ledger)
open LaneEndCredit (limit)
variable {a b x prev : Ptr} {logs : List Bytes}
open BackstopReleasePosted (name Excludes Balances Posted kept different after skip)

variable (h : Prefix s p len xs rt f rest)
include h

theorem charge (fr : Frame s t 808) (lo : 5 < j) (hi : j < xs.length)
    (cashKey : z.cash = name s p xs j)
    (size : (record s p xs j).data.length = 76)
    (effect : LaneEndPaid.Effect t u (ptr p xs 1) (ptr p xs j) f.margin.raw
      (record s p xs j) (credit (state f z).money) paid) (depth : u.stackSp = t.stackSp)
    (ok : pay z.ledger (credit (state f z).money) = some paid)
    (cap : read f.margin.raw.data 83 8 + credit (state f z).money ≤ limit) :
    Posted s u p len xs f z paid := by
  have effect' : LaneEndPaid.Effect t u (dataPtr (slots p len xs).m) (ptr p xs j) f.margin.raw
      (record s p xs j) (credit (state f z).money) paid := effect
  have sc := setup h fr (by decide) (by decide)
  have info := data h fr
  have L := layout h
  have a := L.root
  have b := L.before
  have c := L.cap
  have d := L.middle
  have e := L.pos
  have g := L.after
  have last := after h lo hi
  have ms := L.ms
  have ps := L.ps
  have level := fr.level
  have space := h.space
  refine ⟨⟨depth ▸ sc.room,depth ▸ sc.under,depth ▸ sc.aligned,depth ▸ sc.low,?_,?_,?_⟩,
    by rw [depth];omega,by rw [depth];omega,effect.quiet.trans fr.trace,
    ⟨⟨effect.margin,?_⟩,⟨?_,rfl⟩,⟨?_,ps⟩,⟨?_,rfl⟩⟩,?_,ok,.inr cap,?_⟩
  · refine kept sc.margin ?_
    rw [asBytes,width]
    intro k start endAt
    exact effect'.outside _ (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · refine kept sc.capacity ?_
    rw [asBytes,width]
    intro k start endAt
    exact effect'.outside _ (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · refine kept sc.position ?_
    rw [asBytes,width]
    intro k start endAt
    exact effect'.outside _ (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · rw [credited,LaneEndField.len (by omega),ms]
  · refine kept info.capacity.image ?_
    intro k start endAt
    exact effect'.outside _ (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · refine kept info.position.image ?_
    intro k start endAt
    exact effect'.outside _ (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · refine kept info.budget.image ?_
    intro k start endAt
    exact effect'.outside _ (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · intro k _ hk keyEq
    obtain rfl := different h hi hk (cashKey.symm.trans keyEq)
    exact ⟨size,effect.balances,LaneEndPosted.length size paid⟩
  · intro k high away excl
    exact (effect.outside k away (excl j lo hi cashKey)).trans (fr.keep k high)

end Program.BackstopReleaseCharge
