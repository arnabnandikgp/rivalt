import BackstopReleaseTail

namespace Program.BackstopReleasePrefix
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

structure Typed (f : Fixed) : Prop where
  margin : f.margin.raw.data.length = 1698
  position : f.position.raw.data.length = 157

structure Prefix (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (rt : Runtime)
    (f : Fixed) (rest : List Row) : Prop where
  input : StartInput.Input s p len xs rt (f.list rest)
  fresh : BankOriginal.Unique xs
  typed : Typed f
  cs : 127 ≤ f.capacity.raw.data.length
  bs : 76 ≤ f.budget.raw.data.length
  many : 6 ≤ xs.length
  ms : record s p xs 1 = f.margin.raw
  cap : record s p xs 2 = f.capacity.raw
  ps : record s p xs 3 = f.position.raw
  bud : record s p xs 5 = f.budget.raw
  space : 1504 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0

theorem build (input : StartInput.Input s p len xs rt (f.list rest))
    (ok : approved rt (message s p xs len) f rest) (typed : Typed f) (big : 1504 < s.stackSp.toNat)
    (align : s.stackSp.toNat % 8 = 0) : Prefix s p len xs rt f rest := by
  have many := BackstopReleaseHeader.many input
  have fresh := (BackstopReleaseOriginal.unique input).mpr ok.2.1
  have entry (i : Nat) (lt : i < 6) := input.original i (by omega) (fresh i (by omega))
  exact ⟨input,fresh,typed,ok.2.2.1.1.2.2.2.1.2.1,ok.2.2.1.2.2.2.2.2.1.2.1,many,
    congrArg (·.raw) (Option.some.inj (entry 1 (by decide))).symm,
    congrArg (·.raw) (Option.some.inj (entry 2 (by decide))).symm,
    congrArg (·.raw) (Option.some.inj (entry 3 (by decide))).symm,
    congrArg (·.raw) (Option.some.inj (entry 5 (by decide))).symm,big,align⟩

variable (h : Prefix s p len xs rt f rest)
include h

theorem table : BankTable.Table s p xs len := ⟨h.input.bank.wire,h.input.bank.low,h.fresh⟩

theorem before (le : i < j) (hi : j < xs.length) :
    (ptr p xs i).toNat + (record s p xs i).data.length ≤ (keyPtr (accPtr p xs j)).toNat := by
  have bound := BankRegion.ends (table h) (Nat.lt_trans le hi) le (Nat.le_of_lt hi)
  change (ptr p xs i).toNat+_ ≤ _ at bound
  rw [BankTable.size,(BankTable.bound (table h) hi).key]
  omega

theorem apart (le : i < j) (hi : j < xs.length) :
    (ptr p xs i).toNat + (record s p xs i).data.length ≤ (ptr p xs j).toNat := by
  have bound := before h le hi
  have key := (BankSpan.before (BankTable.bound (table h) hi)).1
  unfold ptr at *
  omega

theorem layout : Layout (slots p len xs) f := by
  have many := h.many
  refine ⟨h.typed.margin,h.typed.position,h.cs,h.bs,?_,?_,?_,?_,?_,?_⟩
  · exact (BankSpan.before (BankTable.bound (table h) (i:=1) (by omega))).1
  · rw [← h.typed.margin,←h.ms];exact before h (j:=2) (by decide) (by omega)
  · exact (BankSpan.before (BankTable.bound (table h) (i:=2) (by omega))).1
  · rw [←h.cap];exact before h (j:=3) (by decide) (by omega)
  · exact (BankSpan.before (BankTable.bound (table h) (i:=3) (by omega))).1
  · rw [← h.typed.position,←h.ps];exact apart h (j:=5) (by decide) (by omega)

theorem image (fr : Frame s t used) (hi : i < xs.length) :
    BytesAt t (ptr p xs i) (record s p xs i).data := by
  have slot := BankTable.slot (table h) hi
  exact keepInput slot.data (Nat.le_trans h.input.bank.low slot.high) (below fr)

theorem data (fr : Frame s t used) : Data t (slots p len xs) f
    f.margin.raw f.capacity.raw f.position.raw f.budget.raw := by
  have many := h.many
  refine ⟨⟨?_,h.typed.margin⟩,⟨?_,rfl⟩,⟨?_,h.typed.position⟩,⟨?_,rfl⟩⟩
  · rw [←h.ms];exact image h fr (by omega)
  · rw [←h.cap];exact image h fr (by omega)
  · rw [←h.ps];exact image h fr (by omega)
  · rw [←h.bud];exact image h fr (by omega)

theorem setup (fr : Frame s t used) (sm : used ≤ 808) (align : used%8 = 0) :
    Setup t (slots p len xs) f := by
  have many := h.many
  have low := h.input.bank.low
  have level := fr.level
  have big := h.space
  have alg := h.aligned
  have addr (i : Nat) (lt : i < 6) := (BankTable.slot (table h) (i:=i) (by omega)).info.address
  refine ⟨by omega,by omega,by omega,?_,?_,?_,?_⟩
  · exact Nat.le_trans (show t.stackSp.toNat ≤ s.stackSp.toNat by omega) (addr 1 (by decide)).above
  · rw [←h.ms];exact (keyAfter (addr 1 (by decide)) fr).bytes
  · rw [←h.cap];exact (keyAfter (addr 2 (by decide)) fr).bytes
  · rw [←h.ps];exact (keyAfter (addr 3 (by decide)) fr).bytes

end Program.BackstopReleasePrefix
