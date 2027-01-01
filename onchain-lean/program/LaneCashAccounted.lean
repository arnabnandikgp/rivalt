import LaneCashBody
import LaneCashReceipt

namespace Program.LaneCashAccounted
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts terms roles bound)
open LaneCashPlan (Plan)
open LaneCashHost (clearing attempt prepare revert early separate)
open CollectSequence (bind)
open CollectPoolLocator (Layout)
open LaneCashEvents (revision)
open OwnerTriple (logged)
open LaneCashThrough (Refused)
open LaneCashFinalState (Committed)
open AccountView (dataPtr keyPtr)
open LaneCashSample (Message amountWord)
open LaneCashEndInput (Extra)
open LaneCashChain (Paid)
open LaneCashReceipt (Allowed)
open LaneCashBody (decoded)
variable {s u z : SvmState} {ctx r layout b ix : Ptr} {a : Accounts} {rows : List Raw} {msg : Bytes}
    {D : Layout} {plan : Plan} {out : Venue.Tick.Change} {ma pos lane : Ptr}
    {rt : LaneCashHost.Runtime}

structure RequestAt (rt : LaneCashHost.Runtime) (a : Accounts) (rows : List Raw)
    (msg : Bytes) : Prop where
  checks : bound (clearing rt) a msg = true
  distinct : separate a rows = true

theorem prepared (h : RequestAt rt a rows msg) :
    prepare rt a rows msg = some plan ↔
      LaneCashPrior.valid rt.venue a rows = true ∧
      LaneCashPlan.plan rt.venue a rows (terms msg) = some plan ∧ revision a < 2^64 := by
  simp [prepare,h.checks,h.distinct,guard,Option.bind_eq_some_iff]

theorem noPlan (h : RequestAt rt a rows msg)
    (bad : ¬LaneCashPrior.valid rt.venue a rows = true ∨
      LaneCashPlan.plan rt.venue a rows (terms msg) = none ∨ ¬revision a < 2^64) :
    prepare rt a rows msg = none := by
  cases op : prepare rt a rows msg with
  | none => rfl
  | some p =>
    obtain ⟨valid,ok,rev⟩ := (prepared h).mp op
    rcases bad with no|absent|full
    · contradiction
    · rw [absent] at ok;contradiction
    · contradiction

def Result (D : Layout) (z : SvmState) (ctx ma pos lane r : Ptr) (a : Accounts)
    (rows : List Raw) (rt : LaneCashHost.Runtime) (msg : Bytes) (op : SolanaM Unit) :=
  (∃ plan out u, Allowed rt a rows msg plan out ∧ op z = .ok () u ∧
    Committed D z u ctx ma pos lane r a rows plan out ∧
    traceOf u = traceOf (logged z (attempt rt a rows msg).events)) ∨
  (∃ events, attempt rt a rows msg = revert (roles a ++ rows) events ∧ Refused z op events)

theorem finish (h : LaneCashChain.Input D z ctx (dataPtr ma) (dataPtr pos) r layout
      (keyPtr pos) a rows (clearing rt)) (im : Message z ix msg)
    (more : Extra z ma pos lane b r a) (request : RequestAt rt a rows msg)
    (clock : z.slot.toNat = rt.venue.clock.slot)
    (ok : LaneCashChain.run ctx (dataPtr ma) (dataPtr pos) (dataPtr lane) b r
      (amountWord msg) layout (terms msg).into z = .ok () s)
    (paid : Paid D z s ctx (dataPtr ma) (dataPtr pos) r a rows rt.venue (terms msg) plan out) :
    Result D z ctx ma pos lane r a rows rt msg (decoded ctx ma pos lane b r layout a msg) := by
  have prepared := (prepared request).mpr ⟨paid.prior,paid.planOk,paid.revisionOk⟩
  have start : LaneCashEndInput.Input D z s ctx ma pos lane b r a rows rt.venue
      (terms msg) plan out := ⟨h.orig,h.window,more,paid⟩
  rcases LaneCashFinalState.decision start (LaneCashSample.fraction h) (LaneCashSample.value im) with
    ⟨space,u,op,done,tr⟩|⟨full,code,u,op,tr⟩
  · have allowed := LaneCashReceipt.allows.mpr ⟨prepared,paid.migrated,space⟩
    refine Or.inl ⟨plan,out,u,allowed,by rw [decoded,bind ok,op],done,?_⟩
    rw [LaneCashReceipt.accepted allowed]
    rw [clock] at tr
    exact tr
  · exact Or.inr ⟨early a plan out.location,
      by simp only [attempt,prepared,paid.migrated,full,Bool.false_eq_true,ite_false],
      code,u,by rw [decoded,bind ok,op],tr⟩

end Program.LaneCashAccounted
