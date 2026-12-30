import BankActiveWire

namespace Program.BankActiveSigned
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open ActivateWire BankActiveProbe BankActiveWire BankActivation BankWire Governance BankAuthority BankTable
variable {xs : List SerializedAccSpec} {e : Governance.Env} {keys : Nat → Key}

theorem clean (h : BankObserved.Input s p xs len) (wide : 16 ≤ len) (count : xs.length = 14)
    (body : BankActiveRequired.Body xs (BankObserved.receiver s p xs len)) :
    ActivateWire.entry p s = Activate.entry p s := by
  have no : ¬ (xs.length < 14 ∨ len < 16) := by
    rintro (small|short)
    · omega
    exact (UInt64.not_lt.mpr wide) short
  rw [route h.wire,ite_eq_left (by omega : 10 ≤ xs.length),ite_eq_right no,ite_eq_left count,
    passAll h count body]

theorem quiet (wire : ValidSerializedInput s p xs len) :
    observed (ActivateWire.entry p s) = traceOf s := by
  rw [route wire]
  split
  · split
    · exact BankActiveShort.shortTrace _ _ _ _ s
    split
    · have same := unchanged (accPtr p xs 10) s
      cases eq : four (accPtr p xs 10) s with
      | ok a v =>
        rw [eq] at same
        change v = s at same
        subst v
        exact BankActiveTrace.trace wire
      | err c v =>
        rw [eq] at same
        change v = s at same
        subst v
        rfl
    exact BankActiveTrace.trace wire
  rfl

theorem inner (wire : ValidSerializedInput s p xs len)
    (ok : ActivateWire.entry p s = .ok () t) : Activate.entry p s = .ok () t := by
  rw [route wire] at ok
  split at ok
  · split at ok
    · obtain ⟨_,_,fail,_⟩ := BankActiveShort.shortFails p (OwnerPair.program p xs len)
        (UInt64.ofNat xs.length) len s
      rw [fail] at ok
      contradiction
    split at ok
    · have same := unchanged (accPtr p xs 10) s
      cases eq : four (accPtr p xs 10) s with
      | err => rw [eq] at ok;contradiction
      | ok a v =>
        rw [eq] at ok same
        change v = s at same
        subst v
        exact ok
    exact ok
  contradiction

variable (h : BankActiveComplete.Runtime s p xs len e keys)
include h

theorem success : ActivateWire.entry p s = .ok () t ↔ Activate.entry p s = .ok () t := by
  refine ⟨inner h.serialized.wire,fun ok => ?_⟩
  obtain ⟨count,wide,_⟩ := BankActiveFront.form h.serialized.wire ok
  obtain ⟨_,_,body⟩ := BankActiveRequired.required h.serialized h.room ok
  rw [clean h.serialized wide count body]
  exact ok

theorem decision : (∃ t, ActivateWire.entry p s = .ok () t) ↔ Request s p xs len e keys := by
  simp only [success h,BankActivation.decision h]

theorem complete : Receipt s p xs len e keys (ActivateWire.entry p s) := by
  cases step : ActivateWire.entry p s with
  | ok a v =>
    cases a
    have claim := BankActivation.receipt h
    rw [(success h).mp step] at claim
    exact claim
  | err code scratch =>
    have same := quiet h.serialized.wire
    rw [step] at same
    refine ⟨?_,same,rfl⟩
    intro valid
    obtain ⟨_,ok⟩ := (decision h).mpr valid
    rw [step] at ok
    contradiction

theorem refused : (¬ Request s p xs len e keys) ↔
    ∃ code scratch, ActivateWire.entry p s = .err code scratch ∧ traceOf scratch = traceOf s ∧
      OwnerReceipt.visible s (ActivateWire.entry p s) = s := by
  have claim := complete h
  cases step : ActivateWire.entry p s with
  | ok a v =>
    cases a
    rw [step] at claim
    exact ⟨fun no => (no claim.1).elim,by rintro ⟨_,_,bad,_⟩;contradiction⟩
  | err code scratch =>
    rw [step] at claim
    exact ⟨fun _ => ⟨code,scratch,rfl,claim.2.1,rfl⟩,fun _ => claim.1⟩

theorem counters (ok : ActivateWire.entry p s = .ok () t) :
    (word (row t p xs 4) 42).toNat = (word (row s p xs 4) 42).toNat+1 ∧
    byte (row t p xs 4) 50 = 2 ∧ word (row t p xs 5) 169 = word (row t p xs 4) 42 ∧
    (word (row t p xs 5) 230).toNat = (word (row s p xs 5) 230).toNat+1 ∧
    field (row t p xs 5) 181 49 = field (row s p xs 5) 181 49 ∧
    field (row t p xs 5) 238 5 = field (row s p xs 5) 238 5 :=
  BankActivation.counters h ((success h).mp ok)

open BankActivationResult

theorem classification (wide : 16 ≤ len) (size : xs.length = 14)
    (head : (message s p xs len).take 8 = ActivateRoute.tag)
    (distinct : BankAlias.Distinct keys xs.length) (valid : BankActiveRule.Admission e (BankActivePost.rows s p xs)) :
    outcome (ActivateWire.entry p s) = error e.clock (BankActivePost.rows s p xs).st
      (BankActivePost.rows s p xs).a (ActivateInput.rev (message s p xs len)) := by
  have orig := (BankAlias.distinct h.canonical).mpr distinct
  have auth := BankActiveRule.admission.mpr valid
  have body : BankActiveRequired.Body xs (BankObserved.receiver s p xs len) :=
    ⟨BankActiveBody.admin h.id orig size auth.1,
      BankActiveBody.reserves h.id orig size auth.2.1,
      fun _ => BankActiveBody.shards h.id orig size auth.2.2⟩
  rw [clean h.serialized wide size body]
  exact BankActivationCodes.classification wide h size head distinct valid

end Program.BankActiveSigned
