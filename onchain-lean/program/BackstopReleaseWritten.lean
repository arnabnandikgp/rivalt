import BackstopReleaseBridge

namespace Program.BackstopReleaseWritten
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
open BackstopReleaseStages (finish lastStep debit rowStep query)
open LaneEndAfterPay (silent)
variable {opt : Option Extra}
open BackstopReleaseBridge (Residual drainedImages ready separate)
variable {step : SvmStep Unit}

def Reserves (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (z : Extra) (y : State) :=
  ∀ i, 5 < i → i < xs.length → z.residual = name s p xs i →
    (record s p xs i).data.length = 100 ∧
    At t (ptr p xs i) 100 (LaneEndPrior.output (record s p xs i) y.money.prior) ∧
    y.money.residualSeq = read (record s p xs i).data 92 8+1

structure Written (s t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (f : Fixed) (z : Extra) (y : State) : Prop extends
    Data t (slots p len xs) f (writeMargin f.margin.raw y) (writeCap f.capacity.raw y)
      (writePos f.position.raw y) (writeBudget f.budget.raw y) where
  balances : Balances s t p xs z y.money.ledger
  reserves : Reserves s t p xs z y
  outside : ∀ a : Ptr, s.stackSp.toNat ≤ a.toNat → Outside (slots p len xs) f a →
    Excludes s p xs z.cash 76 a → Excludes s p xs z.residual 100 a → t.mem a = s.mem a
  trace : traceOf t = traceOf (OwnerTriple.logged s (events s.slot f (state f z) y))

def failed (f : Fixed) (z : Extra) :=
  if (state f z).money.fraction = 0 then []
  else pending f.margin.raw f.position.raw (state f z) false

def Resolution (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (f : Fixed) (opt : Option Extra) (step : SvmStep Unit) :=
  (∃ z y t, opt = some z ∧ settle (state f z) false = some y ∧ step = .ok () t ∧
    Written s t p len xs f z y) ∨
  (∃ e t, step = .err e t ∧
    ((opt = none ∧ traceOf t = traceOf s) ∨
    (∃ z, opt = some z ∧ settle (state f z) false = none ∧
      traceOf t = traceOf (OwnerTriple.logged s (failed f z)))))

theorem outside (loc : Layout q f) (later : (dataPtr q.b).toNat+f.budget.raw.data.length ≤ a.toNat) :
    Outside q f a := by
  have first := loc.before
  have c := loc.cap
  have d := loc.middle
  have e := loc.pos
  have g := loc.after
  unfold Outside inSpanNat
  omega

variable (h : Prefix s p len xs rt f rest) (paidIn : Posted s t p len xs f z paid)
    (lo : 5 < i) (hi : i < xs.length) (rs : (record s p xs i).data.length = 100)
include h paidIn lo hi rs

theorem written (out : Residual s p len xs t u f i z paid)
    (tms : Terms (record s p xs i) (state f z) x prev)
    (selected : z.residual = name s p xs i)
    (post : Commit u v (slots p len xs) f (state f z) (result (state f z) false paid)) :
    Written s v p len xs f z (result (state f z) false paid) := by
  have L := layout h
  have level := out.level
  have low := paidIn.low
  have endAt := after h lo hi
  have start := paidIn.setup.low
  have owner := L.root
  have a := L.before
  have b := L.cap
  have c := L.middle
  have d := L.pos
  have e := L.after
  refine ⟨post.toData,?_,?_,?_,?_⟩
  · intro j lj hj key
    have next := after h lj hj
    obtain ⟨sz,im⟩ := paidIn.balances j lj hj key
    have diff := separate hi hj rs sz h
    have len' := im.size
    refine ⟨sz,⟨kept im.image ?_,len'⟩⟩
    intro k above within
    change k.toNat < _ + (LaneEndLedger.record (record s p xs j) paid).data.length at within
    rw [len'] at within
    rw [post.outside k (by omega) (outside L (by omega))]
    exact out.outside _ (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · intro j _ hj key
    obtain rfl := different h hi hj (selected.symm.trans key)
    refine ⟨rs,⟨kept out.residual.image ?_,out.residual.size⟩,
      (LaneEndCarry.calculated (k:=false) (paid:=paid) tms).2.2⟩
    intro k above _
    exact post.outside _ (by omega) (outside L (by omega))
  · intro k high away l r
    rw [post.outside k (by omega) away,out.outside k (by omega) away.2.2.1 (r i lo hi selected)]
    exact paidIn.outside _ high away.1 l
  · have quiet := out.trace.trans (LaneEndTail.logs paidIn.trace)
    have stamp : u.slot = s.slot := congrArg (fun z => z.2.1) quiet
    rw [post.trace,stamp,LaneEndTail.logs quiet,events,ite_eq_right tms.nonzero]
    simp only [finalEvents,OwnerTriple.logged,List.map_append,List.append_assoc]

end Program.BackstopReleaseWritten
