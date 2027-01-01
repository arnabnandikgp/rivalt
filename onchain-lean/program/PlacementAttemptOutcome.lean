import PlacementAttemptPosting

namespace Program.PlacementAttemptOutcome
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail rest)
open PlacementChosen (Chosen)
open PlacementPositionRule (address Named)
open PlacementPackedCheck (Allowed step)
open PlacementPositionRoute (page)
open PlacementBranchStart (buffer)
open PlacementContext (base state)
open PlacementContextData (spent Inputs)
open MakerClock (ptr stamp)
open PlacementBankClock (Read)
open PlacementBankOrder (branch)
open PlacementSiteGate (Admissible Prepared)
open PlacementRequestTerms (Valid)
open PlacementRequestRoute (prepare post)
open PlacementOutputDecision (Granted Completed)
variable {s t u v w y z : SvmState} {p len height mask i retained : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {ip : Raw} {k : Key} {b : UInt8} {rt : StartRule.Runtime}

open PlacementOutputEntry (Context)
open PlacementRoute (headers)
open CollectSequence (bind refused)
open PlacementOutputPath (Located)
open PlacementPositionRoute (request)
open PlacementPackedTrailer (rev)
open PlacementPostingPrice (Price Amounts charge)
open PlacementPostingStore (finish)
open PlacementDepartureSteps (depart movement increase)
open PlacementDepartureGate (allUsed)
open PlacementDepartureStart (Start)
open PlacementDepartureRemoval (AllowedMove)
variable {cost total ctx code : Ptr} {a d : SvmState} {m : Nat}

open PlacementAttemptPosting (Request priced reached)
open PlacementDepartureMovement (log)

def Failed (s : SvmState) (p height code : Ptr) (events : List Bytes) :=
  ∃ scratch, PlacementEntry.run p height s = .err code scratch ∧
    traceOf scratch = traceOf (OwnerTriple.logged s events) ∧
    OwnerReceipt.visible s (PlacementEntry.run p height s) = s

def event (ip : Raw) (book : PlacementBank.Rows) :=
  PlacementDepartureMovement.log ip book.exec book.layout (word book.exec 108+1)

theorem commitError {events : List Bytes} (eq : PlacementEntry.run p height s = .err code w)
    (logged : traceOf w = traceOf (OwnerTriple.logged s events)) : Failed s p height code events :=
  ⟨w,eq,logged,by rw [eq];rfl⟩

variable (c : Context s p len height xs e rt keys)
    (r : Request s p len height xs e mask i ip retained)
include c r

theorem pricing :
    (word ip 149 ≠ 0 → Failed s p height 6099 []) ∧
    (word ip 149 = 0 →
      (charge (BankWire.message s p xs len) (rows s p xs).risk ip retained = none →
        Failed s p height 6012 []) ∧
      (charge (BankWire.message s p xs len) (rows s p xs).risk ip retained ≠ none →
        rev (BankWire.message s p xs len) = 0xffffffffffffffff → Failed s p height 6025 [])) := by
  obtain ⟨t,z,k,b,v,facts,pre,prepared,eq⟩ := reached c r
  have room := c.room
  obtain ⟨y,_,_,_,_,_,first,fr,_,step,_⟩ :=
    PlacementPostingDecision.result c.h r.ready (c.tail r.ready) r.chosen facts (by omega)
      r.valid pre prepared
  rw [step,PlacementPostingDecision.response] at eq
  have before : traceOf v = traceOf (OwnerTriple.logged s []) := by
    rw [OwnerTriple.noneLogged,first.trace]
  have later := fr.trace.trans before
  constructor
  · intro bad
    rw [ite_eq_right bad] at eq
    exact commitError eq before
  · intro zero
    rw [ite_eq_left zero] at eq
    constructor
    · intro none
      rw [none,PlacementPostingStore.priced] at eq
      exact commitError eq later
    · intro some exhausted
      obtain ⟨⟨a,b⟩,quote⟩ := Option.ne_none_iff_exists'.mp some
      rw [quote,PlacementPostingStore.priced,ite_eq_left exhausted] at eq
      exact commitError eq later

variable (dust : word ip 149 = 0) (fresh : rev (BankWire.message s p xs len) ≠ 0xffffffffffffffff)
    (price : Price (BankWire.message s p xs len) (rows s p xs).risk ip retained cost total)
include dust fresh price

theorem sequence (exhausted : ¬ (word (rows s p xs).exec 108).toNat+1 < 2^64) :
    Failed s p height 6010 [] := by
  obtain ⟨v,z,ctx,m,first,start,eq⟩ := priced c r dust fresh price
  have stop : depart p len xs ctx i z = .err 6010 z := by
    rw [PlacementDepartureSteps.steps start,ite_eq_right exhausted]
  rw [PlacementOutputSaved.route,refused stop] at eq
  exact commitError eq (by rw [OwnerTriple.noneLogged,start.frame.quiet,first.trace])

theorem afterMovement (room : (word (rows s p xs).exec 108).toNat+1 < 2^64)
    (permitted : AllowedMove e (rest s p xs) ip (rows s p xs).exec (rows s p xs).layout) :
    (allUsed s p len xs e ip = false →
      Failed s p height 6028 [event ip (rows s p xs)]) ∧
    (allUsed s p len xs e ip = true → ¬ increase (rows s p xs) →
      Failed s p height 6010 [event ip (rows s p xs)]) := by
  obtain ⟨v,z,ctx,m,first,start,eq⟩ := priced c r dust fresh price
  obtain ⟨w,moved⟩ :=
    (PlacementDepartureRemoval.decision start.data start.good (word (rows s p xs).exec 108+1)).mpr permitted
  obtain ⟨step,after⟩ :=
    PlacementDepartureGate.following c.h r.ready (c.tail r.ready) start room moved
  have trace : traceOf w = traceOf (OwnerTriple.logged s [event ip (rows s p xs)]) :=
    step.trace.trans (OwnerEmit.loggedTrace _ (start.frame.quiet.trans first.trace))
  have fail (code : Ptr) (stop : depart p len xs ctx i z = .err code w) :
      Failed s p height code [event ip (rows s p xs)] := by
    rw [PlacementOutputSaved.route,refused stop] at eq
    exact commitError eq trace
  constructor
  · intro missed
    apply fail
    rw [after,missed,ite_eq_right (by decide)]
  · intro used exhausted
    apply fail
    letI := PlacementDepartureSteps.decidableIncrease (rows s p xs)
    rw [after,used,ite_eq_left rfl,decide_eq_false exhausted,ite_eq_right (by decide)]

end Program.PlacementAttemptOutcome
