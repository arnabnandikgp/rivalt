import BankObservationPublish

namespace Program.BankObservationRetention
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput GovernCheck BankWire BankTable BankAuthority ObserveMarkRoute
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {i j n used : Nat}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m st a code : Ptr} {profile : UInt8} {keys : Nat → Key}
open BankObservationInputs BankObservationFeed BankOriginal
open BankObservationRequired BankObservationDecision
open BankObservationBank BankObservationRoute
open BankObservationRuntime
open BankTrace BankAdminAttempt BankObservationComplete

/-! Reconstruct the funding read and its separation using the prefix
only. In particular this premise does not include a successful retain. -/
theorem afterPublish (h : Runtime s p xs len e keys lookup)
    (count : xs.length = 6) (tag : (message s p xs len).take 8 = sixTag)
    (first : auth (slots p xs 5 len) 2 (start s) = .ok () t)
    (cfg : fund (slots p xs 5 len) t = .ok () u)
    (mark : refresh (slots p xs 5 len) (ptr s) u = .ok () v) :
    ∃ post, retain (slots p xs 5 len) (ptr s) v = .ok () post := by
  have body := prefixBody h.serialized (by have := h.room;omega) count first cfg mark
  rcases links h (.inr ⟨count,tag⟩) body with small|large
  · have := small.count
    omega
  have linked := BankObservationBank.funded large
  have adm := ObserveAccess.readable linked.read 2
  have read := adm.iff.mp ⟨t,first⟩
  have src := linked.source t u first cfg
  obtain ⟨r,ev,yes,out⟩ := ObserveRefresh.committed src (sameId read) mark
  obtain ⟨post,step,_⟩ := ObserveMarkFinish.complete (adm.frame t first) (linked.funding t first) cfg out
    (ObserveRefresh.nonnegative yes) (by have := src.stateHigh;have := src.layout.state;omega) linked.sep
  exact ⟨post,step⟩

theorem funded (h : Runtime s p xs len e keys lookup)
    (count : xs.length = 6) (tag : (message s p xs len).take 8 = sixTag)
    (err : sixSteps (slots p xs 5 len) (ptr s) (start s) = .err code t) :
    traceOf t = traceOf s := by
  let x := slots p xs 5 len
  have one := BankObservationQuiet.inputs x 2 (start s)
  change sixSteps x _ _ = _ at err
  simp only [sixSteps,Bind.bind,SolanaM.bind] at err
  cases first : auth x 2 (start s) with
  | err c z =>
    rw [first] at err one
    cases err
    exact one
  | ok a v =>
    cases a
    simp only [first] at err one
    have two := BankObservationQuiet.funding x v
    cases cfg : fund x v with
    | err c z =>
      rw [cfg] at err two
      cases err
      exact (show traceOf t = traceOf v from two).trans one
    | ok b u =>
      cases b
      simp only [cfg] at err two
      cases mark : refresh x (ptr s) u with
      | err c z =>
        rw [mark] at err
        cases err
        exact (BankObservationPublish.quiet x _ _ _ _ mark).trans
          ((show traceOf u = traceOf v from two).trans one)
      | ok c w =>
        cases c
        obtain ⟨z,last⟩ := afterPublish h count tag first cfg mark
        change retain x _ _ = _ at last
        simp only [mark,last] at err
        contradiction

end Program.BankObservationRetention
