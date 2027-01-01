import BackstopReleasePrefix
import LaneEndPosted

namespace Program.BackstopReleasePosted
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

abbrev name (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Nat) :=
  some (record s p xs i).account.key

def Excludes (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (k : Option Key)
    (width : Nat) (a : Ptr) :=
  ∀ j, 5 < j → j < xs.length → k = name s p xs j → ¬ inSpanNat (ptr p xs j) width a

def Balances (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (z : Extra) (paid : Ledger) :=
  ∀ j, 5 < j → j < xs.length → z.cash = name s p xs j →
    (record s p xs j).data.length = 76 ∧
    At t (ptr p xs j) 76 (LaneEndLedger.record (record s p xs j) paid)

structure Posted (s t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (f : Fixed) (z : Extra) (paid : Ledger) : Prop where
  setup : Setup t (slots p len xs) f
  extra : 696 < t.stackSp.toNat
  low : t.stackSp.toNat ≤ s.stackSp.toNat
  trace : traceOf t = traceOf s
  start : Data t (slots p len xs) f (credited f.margin.raw (state f z).money)
    f.capacity.raw f.position.raw f.budget.raw
  balances : Balances s t p xs z paid
  paidOk : pay z.ledger (credit (state f z).money) = some paid
  limitOk : credit (state f z).money = 0 ∨
    read f.margin.raw.data 83 8 + credit (state f z).money ≤ limit
  outside : ∀ a : Ptr, s.stackSp.toNat ≤ a.toNat → ¬inSpanNat (ptr p xs 1) 1698 a →
    Excludes s p xs z.cash 76 a → t.mem a = s.mem a

theorem kept {ys : Bytes} (im : BytesAt s b ys) (keep : ∀ a : Ptr,
    b.toNat ≤ a.toNat → a.toNat < b.toNat + ys.length → t.mem a = s.mem a) : BytesAt t b ys := by
  refine ⟨im.fits,?_⟩
  intro j lt
  have room := im.fits
  have eq : (b+UInt64.ofNat j).toNat = b.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
  rw [keep _ (by omega) (by omega),im.data]

variable (h : Prefix s p len xs rt f rest)
include h

theorem different (hi : i < xs.length) (hj : j < xs.length)
    (eq : name s p xs i = name s p xs j) : i = j := by
  have distinct := (BankAlias.distinct h.input.canonical).mp h.fresh
  have a := h.input.canonical.named i hi (h.fresh _ hi)
  have b := h.input.canonical.named j hj (h.fresh _ hj)
  have same := Option.some.inj eq
  change (record s p xs i).account.key = _ at a
  change (record s p xs j).account.key = _ at b
  rw [a,b] at same
  rcases Nat.lt_trichotomy i j with lt|same'|gt
  · exact (distinct j hj i lt same).elim
  · exact same'
  · exact (distinct i hi j gt same.symm).elim

theorem after (lo : 5 < j) (hi : j < xs.length) :
    (dataPtr (slots p len xs).b).toNat+f.budget.raw.data.length ≤ (ptr p xs j).toNat := by
  rw [←h.bud]
  exact apart h lo hi

theorem skip (fr : Frame s t used) (sm : used ≤ 808) (align : used%8 = 0)
    (zero : credit (state f z).money = 0) (empty : z.cash = none) :
    Posted s t p len xs f z z.ledger := by
  have level := fr.level
  have space := h.space
  have m := h.typed.margin
  have same : credited f.margin.raw (state f z).money = f.margin.raw := by
    rw [credited,zero,Nat.add_zero]
    exact LaneEndReorder.original (by omega)
  refine ⟨setup h fr sm align,by omega,by omega,fr.trace,by rw [same];exact data h fr,?_,?_,
    .inl zero,fun a high _ _ => fr.keep a high⟩
  · intro j lo hi eq
    rw [empty] at eq
    contradiction
  · rw [zero];rfl

end Program.BackstopReleasePosted
