import BackstopReleaseSelect

namespace Program.BackstopReleaseDynamic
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
open BackstopReleaseSelect (decideRows)
open BackstopReleaseStages (start)

/-- Runtime answers for the owner search and, if reached after its return,
the domain and cash searches. No lookup result or account is assumed. -/
structure Service (s t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : Runtime) (f : Fixed) : Prop where
  owner : LaneEndFind.answer (t.stackSp-128+88)
    (LaneEndFind.search t (ptr p xs 1) (slots p len xs).pid) =
      rt.env.derive (LaneEndWitness.residualSeeds f.margin.raw)
  cash : ∀ a u, LaneEndLookup.run p xs (remaining xs) (ptr p xs 1) (slots p len xs).pid t = .ok a u →
    ∀ j, 5 < j → j < xs.length →
    LaneEndLedgerView.cfg (env rt) f.margin.raw (tail s p xs) = some (record s p xs j) →
      LaneEndDomain.Service u (ptr p xs j) (slots p len xs).pid (record s p xs j) rt.env.derive

variable (h : Prefix s p len xs rt f rest)
include h

variable (fr : Frame s t 584)
include fr

theorem positive (svc : Service s t p len xs rt f)
    (nz : read f.position.raw.data 149 8 ≠ 0) (zero : read f.margin.raw.data 80 2 = 0) :
    Resolution s p len xs f (choice rt f rest)
      (query (slots p len xs) (remaining xs) (word f.position.raw 149) t) := by
  have lev := fr.level
  have big := h.space
  have ms := h.typed.margin
  have pre := setup h fr (by decide) (by decide)
  have high : t.stackSp.toNat ≤ (ptr p xs 1).toNat :=
    Nat.le_trans pre.low (Nat.le_of_add_right_le (layout h).root)
  have im := BackstopReleaseHeader.images h.input
    (fun i lt => h.fresh i (Nat.lt_of_lt_of_le lt h.many))
  have prog := keyAfter im.base.id fr
  have ctx : LaneEndLookup.Context s t p len (remaining xs) (ptr p xs 1) (slots p len xs).pid xs
      584 f.margin.raw (env rt) rt.env.derive :=
    ⟨h.input.bank,fr,h.fresh,sizeOfInput h.input,ms,(data h fr).margin.image,high,prog,by omega,svc.owner⟩
  cases wanted : LaneEndLookup.request (env rt) rt.env.derive f.margin.raw (tail s p xs) with
  | none =>
    obtain ⟨e,u,err,tr,_⟩ := (LaneEndLookup.refused ctx).mp wanted
    change LaneEndResidual.residual (slots p len xs).b (remaining xs) (dataPtr (slots p len xs).m)
      (slots p len xs).pid t = _ at err
    rw [decideRows h nz zero,wanted,query,fail err]
    exact .inr ⟨e,u,rfl,.inl ⟨rfl,tr.trans fr.trace⟩⟩
  | some row =>
    obtain ⟨i,u,lo,hi,rfl,run,sub,addr,hit⟩ := LaneEndLookup.selected ctx wanted
    have level := sub.level
    have joined : Frame s u 712 := compose fr sub
    have info : LaneEndLedgerView.Context s u p len (remaining xs) (ptr p xs 1)
        (slots p len xs).pid xs 712 f.margin.raw (env rt) rt.env.derive :=
      ⟨h.input.bank,joined,h.fresh,sizeOfInput h.input,ms,(data h joined).margin.image,by omega,
        keyAfter prog sub,by omega,svc.cash _ u run⟩
    change LaneEndResidual.residual (slots p len xs).b (remaining xs) (dataPtr (slots p len xs).m)
      (slots p len xs).pid t = _ at run
    rw [query,bind run,bind addr]
    exact BackstopReleaseSelect.checked h joined info lo hi hit nz zero wanted

theorem zero (none : read f.position.raw.data 149 8 = 0) :
    Resolution s p len xs f (some LaneEndWitness.empty) (finish (slots p len xs) t) := by
  let z := LaneEndWitness.empty
  have empty : (state f z).money.fraction = 0 := none
  have unpaid : credit (state f z).money = 0 := by rw [credit,ite_eq_left empty]
  have init := skip h fr (by decide) (by decide) unpaid rfl
  have im : After t (slots p len xs) f z := by
    have ps := h.typed.position
    have same : drained f.position.raw = f.position.raw := by
      unfold drained
      rw [← none]
      exact LaneEndReorder.original (by omega)
    unfold After
    rw [same]
    exact init.start
  have fund : Funded f.margin.raw f.position.raw (state f z).money z.ledger :=
    ⟨h.typed.margin,h.typed.position,rfl,rfl,.inl empty,init.paidOk,init.limitOk⟩
  rcases BackstopReleaseTail.receipt (layout h) init.setup im fund with
    ⟨yes,v,post,out⟩|⟨no,e,v,err,tr⟩
  · refine .inl ⟨z,_,v,rfl,yes,post,out.toData,?_,?_,?_,?_⟩
    · intro i _ _ eq
      contradiction
    · intro i _ _ eq
      contradiction
    · intro k above away _ _
      have level := fr.level
      exact (out.outside k (by omega) away).trans (fr.keep k above)
    · have stamp : t.slot = s.slot := congrArg (fun z => z.2.1) fr.trace
      rw [out.trace,stamp,LaneEndTail.logs fr.trace,events,ite_eq_left empty]
      rfl
  · refine .inr ⟨e,v,err,.inr ⟨z,rfl,no,?_⟩⟩
    rw [failed,ite_eq_left empty,OwnerTriple.noneLogged]
    exact tr.trans fr.trace

theorem run (svc : read f.position.raw.data 149 8 ≠ 0 → read f.margin.raw.data 80 2 = 0 →
    Service s t p len xs rt f) :
    Resolution s p len xs f (choice rt f rest)
      (release (slots p len xs) (remaining xs) t) := by
  have im := data h fr
  have ms := h.typed.margin
  have ps := h.typed.position
  have frac : t.readU64 (dataPtr (slots p len xs).p+149) = word f.position.raw 149 :=
    OwnerRead.wordAt im.position.image 149 (by omega)
  have shard : t.readU16 (dataPtr (slots p len xs).m+80) = 0 ↔ read f.margin.raw.data 80 2 = 0 := by
    rw [← UInt16.toNat_inj,UInt16.toNat_zero,←OwnerRead.read16 im.margin.image 80 (by omega)]
    rfl
  have num : remaining xs = 0 ↔ rest = [] := by
    rw [←UInt64.toNat_inj,countOf h.input,UInt64.toNat_zero,List.length_eq_zero_iff]
  simp only [start frac,wordZero,shard,num]
  by_cases none : read f.position.raw.data 149 8 = 0
  · rw [ite_eq_left none]
    cases rest with
    | nil =>
      rw [ite_eq_left rfl]
      have chosen : choice rt f [] = some LaneEndWitness.empty := by
        simp [choice,none,guard,LaneEndWitness.read]
      rw [chosen];exact zero h fr none
    | cons a more =>
      have rejected : choice rt f (a::more) = Option.none := by
        simp [choice,none,guard,LaneEndWitness.read]
      rw [rejected,ite_eq_right (List.cons_ne_nil a more)]
      exact .inr ⟨_,t,rfl,.inl ⟨rfl,fr.trace⟩⟩
  · rw [ite_eq_right none]
    split
    · rename_i clear
      exact positive h fr (svc none clear) none clear
    · rename_i bad
      have rejected : choice rt f rest = Option.none := by simp [choice,none,bad,guard]
      rw [rejected]
      exact .inr ⟨_,t,rfl,.inl ⟨rfl,fr.trace⟩⟩

end Program.BackstopReleaseDynamic
