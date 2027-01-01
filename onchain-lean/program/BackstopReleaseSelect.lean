import BackstopReleasePayment

namespace Program.BackstopReleaseSelect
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
open BackstopReleaseWritten (written Written Resolution failed)
open LaneEndAfterPay (needs)
open BackstopReleaseResolve (expected denied resolve)
open LaneEndStages (payIfDue)
open LaneEndCredit (unit)
open LaneEndSigns (wordNat wordZero)
open LaneEndLedgerView (request)
open BackstopReleasePrepare (countOf sizeOfInput)
abbrev carry (f : Fixed) (r : Raw) :=
  LaneEndCredit.carry (read r.data 76 16) (read f.position.raw.data 149 8)

variable (h : Prefix s p len xs rt f rest)
include h

theorem decideRows (nz : read f.position.raw.data 149 8 ≠ 0) (zero : read f.margin.raw.data 80 2 = 0) :
    choice rt f rest =
      match LaneEndLookup.request (env rt) rt.env.derive f.margin.raw (tail s p xs) with
      | none => none
      | some r =>
        if read r.data 76 16 < LaneEndCredit.unit then
          if carry f r = 0 then
            if (remaining xs).toNat = 1 then some (ownerOnly r) else none
          else
            match request (env rt) rt.env.derive f.margin.raw (tail s p xs) with
            | none => none
            | some cash => if (remaining xs).toNat = 3 then some (funded r cash) else none
        else none := by
  rw [choice,BackstopReleaseOriginal.tail h.input h.fresh]
  simp only [zero,or_true,guard,Option.bind_some,Option.bind_eq_bind,ite_true,Pure.pure]
  rw [← LaneEndSelect.comparison]
  simp only [LaneEndSelect.select,ite_eq_right nz,show (tail s p xs).length = (remaining xs).toNat by rw [←BackstopReleaseOriginal.tail h.input h.fresh,List.length_map,countOf h.input],Option.bind_eq_bind]
  cases LaneEndLookup.request (env rt) rt.env.derive f.margin.raw (tail s p xs) with
  | none => rfl
  | some r =>
    by_cases valid : read r.data 76 16 < LaneEndCredit.unit
    · by_cases zero : carry f r = 0
      · unfold carry at zero
        by_cases one : (remaining xs).toNat = 1 <;> simp [guard,valid,carry,zero,one]
      · unfold carry at zero
        cases request (env rt) rt.env.derive f.margin.raw (tail s p xs) <;>
          by_cases three : (remaining xs).toNat = 3 <;> simp [guard,valid,carry,zero,three]
    · simp [guard,valid]


omit h in
theorem charged (nz : read f.position.raw.data 149 8 ≠ 0)
    (old : z.prior = read row.data 76 16) :
    credit (state f z).money = carry f row := by
  have nonzero : (state f z).money.fraction ≠ 0 := nz
  rw [credit,ite_eq_right nonzero]
  change LaneEndCredit.carry z.prior _ = _
  rw [old];rfl

variable (fr : Frame s t 712)
    (ctx : LaneEndLedgerView.Context s t p len (remaining xs) (ptr p xs 1) (slots p len xs).pid xs
      712 f.margin.raw (env rt) rt.env.derive)
    (lo : 5 < i) (hi : i < xs.length) (im : At t (ptr p xs i) 100 (record s p xs i))

include fr ctx lo hi im

theorem checked (nz : read f.position.raw.data 149 8 ≠ 0) (zero : read f.margin.raw.data 80 2 = 0)
    (found : LaneEndLookup.request (env rt) rt.env.derive f.margin.raw (tail s p xs) = some (record s p xs i)) :
    Resolution s p len xs f (choice rt f rest)
      (rowStep (slots p len xs) (remaining xs) (ptr p xs i) (word f.position.raw 149) t) := by
  rw [decideRows h nz zero,found,BackstopReleaseStages.priorStep im]
  by_cases valid : read (record s p xs i).data 76 16 < unit
  · simp only [ite_eq_left valid]
    have terms (z : Extra) (prior : z.prior = read (record s p xs i).data 76 16)
        (seq : z.sequence = read (record s p xs i).data 92 8) :
        Terms (record s p xs i) (state f z) (word f.position.raw 149) (t.readU64 (ptr p xs i + 76)) :=
      ⟨nz,wordNat ..,((LaneEndPrior.valid im).2 valid).trans prior.symm,
        prior.symm,seq.symm,show z.prior < unit by rw [prior];exact valid⟩
    let row := record s p xs i
    have tms := terms (ownerOnly row) rfl rfl
    have owner := charged (z:=ownerOnly row) (row:=row) nz rfl
    have value := (LaneEndCarry.calculated (k:=false) (paid:=(ownerOnly row).ledger) tms).1.trans owner
    by_cases small : carry f (record s p xs i) = 0
    · have pre := skip h fr (by decide) (by decide) (owner.trans small) rfl
      rw [ite_eq_left small,debit,bind (LaneEndStages.skipPayment (value.trans small))]
      have resp := resolve (n:=remaining xs) h pre lo hi im.size tms rfl
      rw [expected,LaneEndAfterPay.width,owner,small,ite_eq_left (rfl : (0:Nat) = 0)] at resp
      exact resp
    · have pos := Nat.pos_of_ne_zero (mt value.symm.trans small)
      rw [ite_eq_right small]
      cases got : request (env rt) rt.env.derive f.margin.raw (tail s p xs) with
      | none => exact BackstopReleasePayment.missing fr ctx pos got _
      | some cash =>
        have resp := BackstopReleasePayment.payment h fr ctx pos lo hi im.size got
          (terms (funded row cash) rfl rfl)
        have due := charged (z:=funded row cash) (row:=row) nz rfl
        rw [expected,LaneEndAfterPay.width,due,ite_eq_right small] at resp
        exact resp
  · simp only [ite_eq_right valid]
    exact .inr ⟨_,t,rfl,.inl ⟨rfl,fr.trace⟩⟩

end Program.BackstopReleaseSelect
