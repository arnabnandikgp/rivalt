import BackstopReleaseStages

namespace Program.BackstopReleaseBridge
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag n : Ptr} {xs : List SerializedAccSpec}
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
open BackstopReleaseStages (finish lastStep debit rowStep query)
open LaneEndAfterPay (silent)
variable {opt : Option Extra}
abbrev Residual (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (t u : SvmState) (f : Fixed) (i : Nat) (z : Extra) (paid : Ledger) :=
  LaneEndCarryLog.Commit t u (slots p len xs).p (ptr p xs i) f.position.raw (record s p xs i)
    (result (state f z) false paid).money.prior
    (LaneEndEvents.residual f.margin.raw f.position.raw (state f z) (result (state f z) false paid))


theorem separate (hi : i < xs.length) (hj : j < xs.length)
    (sz : (record s p xs i).data.length = 100) (ls : (record s p xs j).data.length = 76)
    (h : Prefix s p len xs rt f rest) :
    (ptr p xs i).toNat+100 ≤ (ptr p xs j).toNat ∨
    (ptr p xs j).toNat+76 ≤ (ptr p xs i).toNat := by
  have ne : i ≠ j := by intro eq;subst j;omega
  rcases Nat.lt_or_gt_of_ne ne with lt|gt
  · exact .inl (by rw [← sz];exact apart h lt hj)
  · exact .inr (by rw [← ls];exact apart h gt hi)

variable (h : Prefix s p len xs rt f rest) (paidIn : Posted s t p len xs f z paid)
    (lo : 5 < i) (hi : i < xs.length) (size : (record s p xs i).data.length = 100)
include h paidIn lo hi size

theorem owner : At t (ptr p xs i) 100 (record s p xs i) := by
  have L := layout h
  have a := L.before
  have b := L.cap
  have c := L.middle
  have d := L.pos
  have e := L.after
  have high := after h lo hi
  have orig := BankTable.slot (BackstopReleasePrefix.table h) hi
  have start : s.stackSp.toNat ≤ (ptr p xs i).toNat := Nat.le_trans h.input.bank.low orig.high
  refine ⟨kept (b:=ptr p xs i) orig.data ?_,size⟩
  intro k startAt endAt
  refine paidIn.outside _ (by omega) ?_ ?_
  · change ¬inSpanNat (dataPtr (slots p len xs).m) 1698 k
    unfold inSpanNat;omega
  · intro j low hj keyEq
    have sz := (paidIn.balances j low hj keyEq).1
    have diff := separate hi hj size sz h
    unfold inSpanNat;omega

theorem ready : LaneEndCarryLog.Ready t (slots p len xs).m (slots p len xs).p (ptr p xs i)
    f.margin.raw f.position.raw (record s p xs i) (state f z) := by
  have L := layout h
  have a := L.root
  have b := L.before
  have c := L.cap
  have d := L.middle
  have e := L.pos
  have g := L.after
  have high := after h lo hi
  have k := paidIn.setup.low
  have space := paidIn.extra
  exact ⟨L.ms,⟨paidIn.start.margin.image,by omega⟩,⟨paidIn.setup.margin,k⟩,
    ⟨paidIn.setup.position,by omega⟩,paidIn.start.position,owner h paidIn lo hi size,
    by omega,by omega,by omega,a,by omega,e⟩

omit size in
theorem drainedImages (out : Residual s p len xs t u f i z paid) :
    Setup u (slots p len xs) f ∧ After u (slots p len xs) f z := by
  have L := layout h
  have a := L.root
  have b := L.before
  have c := L.cap
  have d := L.middle
  have e := L.pos
  have g := L.after
  have high := after h lo hi
  have k := paidIn.setup.low
  have space := paidIn.extra
  have align := paidIn.setup.aligned
  have low := paidIn.setup.under
  have lev := out.level
  have ms := paidIn.start.margin.size
  refine ⟨⟨by omega,by omega,by omega,by omega,?_,?_,?_⟩,
    ⟨⟨?_,ms⟩,⟨?_,rfl⟩,out.position,⟨?_,rfl⟩⟩⟩
  · refine kept paidIn.setup.margin ?_
    rw [asBytes,width]
    intro j lo hi
    exact out.outside _ (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · refine kept paidIn.setup.capacity ?_
    rw [asBytes,width]
    intro j lo hi
    exact out.outside _ (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · refine kept paidIn.setup.position ?_
    rw [asBytes,width]
    intro j lo hi
    exact out.outside _ (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · refine kept paidIn.start.margin.image ?_
    intro j lo hi
    exact out.outside _ (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · refine kept paidIn.start.capacity.image ?_
    intro j lo hi
    exact out.outside _ (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · refine kept paidIn.start.budget.image ?_
    intro j lo hi
    exact out.outside _ (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)

end Program.BackstopReleaseBridge
