import BackstopReleaseDynamic
import LaneEndBankRead

namespace Program.BackstopReleaseReadback
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest : List Row}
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
open BackstopReleaseWritten (written Written Resolution failed)
open LaneEndAfterPay (needs)
open BackstopReleaseResolve (expected denied resolve)
open LaneEndStages (payIfDue)
open LaneEndCredit (unit)
open LaneEndSigns (wordNat wordZero)
open LaneEndLedgerView (request)
open BackstopReleasePrepare (countOf sizeOfInput)
open BackstopReleaseSelect (decideRows)
open BackstopReleaseStages (start)
open LaneEndBankRead (readAt)
open BackstopReleaseDynamic (Service)
open BankTable (records)

def Writes (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (z : Extra) (i : Nat) :=
  i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 5 ∨
    5 < i ∧ (z.residual = name s p xs i ∨ z.cash = name s p xs i)

variable (h : Prefix s p len xs rt f rest) (out : Written s t p len xs f z y)
include h out

theorem only : BankRegion.Only s t p xs (Writes s p xs z) := by
  intro q high keep
  have many := h.many
  have excluded (i : Nat) (hi : i < xs.length) (write : Writes s p xs z i) :
      ¬ inSpanNat (ptr p xs i) (record s p xs i).data.length q := by
    rw [BankTable.size]
    exact keep i hi write
  refine out.outside q high ⟨?_,?_,?_,?_⟩ ?_ ?_
  · rw [←h.typed.margin,←h.ms];exact excluded 1 (by omega) (by simp [Writes])
  · rw [←h.cap];exact excluded 2 (by omega) (by simp [Writes])
  · rw [←h.typed.position,←h.ps];exact excluded 3 (by omega) (by simp [Writes])
  · rw [←h.bud];exact excluded 5 (by omega) (by simp [Writes])
  · intro i lo hi eq
    rw [← (out.balances i lo hi eq).1]
    exact excluded i hi (by simp [Writes,lo,eq])
  · intro i lo hi eq
    rw [← (out.reserves i lo hi eq).1]
    exact excluded i hi (by simp [Writes,lo,eq])

theorem preserve :
    BankRetain.Preserved s t p xs len (Writes s p xs z) ∧ MakerReadback.Balances s t p xs := by
  have kept := BankRetain.preserve (BackstopReleasePrefix.table h) (only h out)
  refine ⟨kept,?_⟩
  intro i hi
  exact (BankOwnerNames.balance kept.serialized (BankTable.member hi) (h.fresh i hi)).trans
    (BankOwnerNames.balance h.input.bank.wire (BankTable.member hi) (h.fresh i hi)).symm

theorem projected (lo : 5 < i) (hi : i < xs.length) :
    record t p xs i = LaneEndWitness.write z y (record s p xs i) := by
  unfold LaneEndWitness.write
  split
  · rename_i hit
    obtain ⟨sz,im,seq⟩ := out.reserves i lo hi hit.symm
    rw [readAt im sz,seq];rfl
  split
  · rename_i hit
    obtain ⟨sz,im⟩ := out.balances i lo hi hit.symm
    rw [readAt im sz];rfl
  rename_i noR noL
  exact (preserve h out).1.sameRecord i hi (by
    rintro (one|two|three|five|⟨_,res|cash⟩)
    · omega
    · omega
    · omega
    · omega
    · exact noR res.symm
    · exact noL cash.symm)

theorem extras :
    tail t p xs = (tail s p xs).map (LaneEndWitness.write z y) := by
  rw [tail,tail,records,records,← List.map_drop,← List.map_drop,List.map_map]
  refine List.map_congr_left ?_
  intro i hi
  rw [List.range_eq_range',List.drop_range'] at hi
  obtain ⟨j,hj,rfl⟩ := List.mem_range'.mp hi
  exact projected h out (by omega) (by omega)

theorem readback :
    records t p xs = (outputs f rest z y).map (·.raw) := by
  have many := h.many
  have owner : record s p xs 0 = f.owner.raw :=
    congrArg (·.raw) (Option.some.inj (h.input.original 0 (by omega) (h.fresh 0 (by omega)))).symm
  have exec : record s p xs 4 = f.membership.raw :=
    congrArg (·.raw) (Option.some.inj (h.input.original 4 (by omega) (h.fresh 4 (by omega)))).symm
  have keep := (preserve h out).1
  have m := readAt (i:=1) (s:=s) (p:=p) (xs:=xs) out.margin (by rw [h.ms,h.typed.margin])
  have c := readAt (i:=2) (s:=s) (p:=p) (xs:=xs) out.capacity (by rw [h.cap])
  have a := readAt (i:=3) (s:=s) (p:=p) (xs:=xs) out.position (by rw [h.ps,h.typed.position])
  have b := readAt (i:=5) (s:=s) (p:=p) (xs:=xs) out.budget (by rw [h.bud])
  rw [LaneEndBankRead.rows many,keep.sameRecord 0 (by omega) (by unfold Writes;omega),
    keep.sameRecord 4 (by omega) (by unfold Writes;omega),m,c,a,b,owner,exec,h.ms,h.cap,h.ps,h.bud,
    extras h out,←BackstopReleaseOriginal.tail h.input h.fresh,List.map_map,BackstopReleaseRule.outputs]
  simp only [List.map_cons,List.map_map]
  rfl

end Program.BackstopReleaseReadback
