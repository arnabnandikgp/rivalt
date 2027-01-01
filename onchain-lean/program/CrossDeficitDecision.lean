import CrossDeficitScan

namespace Program.CrossDeficitDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}
open CrossDeficitPlan (Track step sequence scan first finish fits result signal gate output rewrite attempt)
variable {a : Track} {out : List Row} {events : List Bytes}

abbrev checked (rt : Runtime) (slot : UInt64) (ix : Bytes) (b : Bundle) (rest : List Row)
    (xs : List Item) :=
  ready rt b ix rest ∧
  (List.range (count b)).mapM (load rt slot b rest) = some xs ∧ admissible b xs

abbrev approved (rt : Runtime) (slot : UInt64) (ix : Bytes) (b : Bundle) (rest : List Row)
    (xs : List Item) (a : Track) :=
  checked rt slot ix b rest xs ∧ scan (first b) xs = (a,true) ∧ finish b rest xs a ∧ fits b a

def trace (b : Bundle) (xs : List Item) (a : Track) :=
  a.additions.map (gate b) ++ [signal b xs a]

theorem inspected : inspect rt slot ix b rest = some xs ↔ checked rt slot ix b rest xs := by
  simp only [inspect,Bind.bind,Option.bind_eq_some_iff,guard]
  constructor
  · rintro ⟨_,pre,ys,read,_,test,done⟩
    split at pre
    · rename_i valid
      split at test
      · rename_i verified
        cases done
        exact ⟨valid,read,verified⟩
      · cases test
    · cases pre
  · rintro ⟨pre,read,ok⟩
    exact ⟨(),by rw [ite_eq_left pre];rfl,xs,read,(),by rw [ite_eq_left ok];rfl,rfl⟩

theorem resolved :
    attempt rt slot ix (rows b rest) = (some out,events) ↔
      ∃ xs a, approved rt slot ix b rest xs a ∧ out = rows (output b a) (rest.map (rewrite a)) ∧
        events = trace b xs a := by
  constructor
  · intro op
    change (match inspect rt slot ix b rest with
      | none => (none,[])
      | some xs =>
        let (a,ok) := scan (first b) xs
        result b rest xs a ok) = _ at op
    cases head : inspect rt slot ix b rest with
    | none => rw [head] at op;cases op
    | some xs =>
      cases run : scan (first b) xs with
      | mk a ok =>
        simp only [head,run,result] at op
        split at op
        · rename_i passed
          split at op
          · rename_i room
            obtain ⟨rfl,done⟩ := passed
            cases op
            exact ⟨xs,a,⟨inspected.mp head,run,done,room⟩,rfl,rfl⟩
          · cases op
        · cases op
  · rintro ⟨xs,a,⟨head,run,done,room⟩,rfl,rfl⟩
    simp only [attempt,rows,inspected.mpr head,run,result,true_and,ite_eq_left done,
      ite_eq_left room,trace]

theorem refused :
    (attempt rt slot ix (rows b rest)).1 = none ↔ ¬∃ xs a, approved rt slot ix b rest xs a := by
  constructor
  · rintro fail ⟨xs,a,ok⟩
    rw [resolved.mpr ⟨xs,a,ok,rfl,rfl⟩] at fail
    cases fail
  · intro fail
    cases op : attempt rt slot ix (rows b rest) with
    | mk res events =>
      cases res with
      | none => rfl
      | some out =>
        obtain ⟨xs,a,ok,_⟩ := resolved.mp op
        exact (fail ⟨xs,a,ok⟩).elim

end Program.CrossDeficitDecision
