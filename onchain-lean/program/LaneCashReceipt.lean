import LaneCashHost

namespace Program.LaneCashReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire
open LaneCashPlan
open Governance (Env field asBytes)
open LaneCashMove (Funds)
open Portfolio (Row due settled)
open Venue.Release (leg)
variable {a : Accounts} {e : Env} {xs : List Raw} {p : Plan} {t : Request}
open LaneCashHost (clearing separate room prepare placement attempt commit revert early logs)
open LaneCashEvents (first revision marginRevision laneRevision)
variable {rt : LaneCashHost.Runtime} {msg : Bytes} {c : Venue.Tick.Change}

def Allowed (rt : LaneCashHost.Runtime) (a : Accounts) (xs : List Raw) (msg : Bytes)
    (p : Plan) (c : Venue.Tick.Change) :=
  bound (clearing rt) a msg = true ∧ separate a xs = true ∧ LaneCashPrior.valid rt.venue a xs ∧
  plan rt.venue a xs (terms msg) = some p ∧ revision a < 2^64 ∧
  ((policy a).reservedCash = 0 ∨ LaneCashPrior.orders a = true) ∧
  Venue.Tick.migrate rt.venue a.layout a.execution (journal p xs)
    (LaneCashPrior.origin a) (destination p) (LaneCashPrior.orders a) = some c ∧
  Cross.accountSet xs (c.used ++ witnesses p) = true ∧
  laneRevision a < 2^64 ∧ marginRevision a < 2^64

theorem allows : Allowed rt a xs msg p c ↔
    prepare rt a xs msg = some p ∧ placement rt.venue a xs p = some c ∧ room a = true := by
  simp [Allowed,prepare,placement,room,guard,Option.bind_eq_some_iff,and_assoc]
  intros
  by_cases clear : (policy a).reservedCash = 0 <;> simp [clear]

theorem accepted (ok : Allowed rt a xs msg p c) :
    attempt rt a xs msg = commit rt.venue a p (terms msg) c := by
  obtain ⟨start,placed,limit⟩ := allows.mp ok
  simp only [attempt,start,placed,limit,ite_true]

theorem decision : (attempt rt a xs msg).committed = true ↔
    ∃ p c, Allowed rt a xs msg p c := by
  constructor
  · intro h
    unfold attempt at h
    split at h
    · contradiction
    · rename_i y start
      split at h
      · contradiction
      · rename_i dest placed
        split at h
        · rename_i space
          exact ⟨y,dest,allows.mpr ⟨start,placed,space⟩⟩
        · contradiction
  · rintro ⟨y,dest,h⟩
    rw [accepted h]
    rfl

def Refusal (rt : LaneCashHost.Runtime) (a : Accounts) (xs : List Raw) (msg : Bytes)
    (events : List Bytes) :=
  (prepare rt a xs msg = none ∧ events = []) ∨
  ∃ y, prepare rt a xs msg = some y ∧
    ((placement rt.venue a xs y = none ∧ events = first a y) ∨
      ∃ dest, placement rt.venue a xs y = some dest ∧ room a = false ∧
        events = early a y dest.location)

theorem refused (h : ¬ ∃ p c, Allowed rt a xs msg p c) :
    let r := attempt rt a xs msg
    r.rows = roles a ++ xs ∧ r.committed = false ∧ logs r = [] ∧ Refusal rt a xs msg r.events := by
  unfold attempt
  split
  · rename_i bad
    exact ⟨rfl,rfl,rfl,Or.inl ⟨bad,rfl⟩⟩
  · rename_i y start
    split
    · rename_i bad
      exact ⟨rfl,rfl,rfl,Or.inr ⟨y,start,Or.inl ⟨bad,rfl⟩⟩⟩
    · rename_i dest placed
      split
      · rename_i space
        exact False.elim (h ⟨y,dest,allows.mpr ⟨start,placed,space⟩⟩)
      · rename_i fail
        exact ⟨rfl,rfl,rfl,Or.inr ⟨y,start,Or.inr ⟨dest,placed,Bool.eq_false_iff.mpr fail,rfl⟩⟩⟩

end Program.LaneCashReceipt
