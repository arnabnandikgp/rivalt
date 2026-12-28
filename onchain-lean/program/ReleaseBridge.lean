import ReleaseArrival

namespace Program.ReleaseBridge
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseRoute ReleaseBranch ReleasePayment
variable {s t u v y post : SvmState} {ctx n left right seq rev i width : Ptr} {b : Slots}
    {mode : Mode} {out : Cross.Stage} {change : Venue.Tick.Change} {ledger : Raw}
    {ix : Bytes} {specs : List SerializedAccSpec}

open ReleaseRequest
variable {w : Book} {res : List Raw × List Bytes}

/-! Identify the original setup and prepared images, plus the inputs
available at each reached payment boundary. No premise asserts the
entry decision or the output of collection, migration or payment. -/
structure Input (s t u : SvmState) (i : Ptr) (specs : List SerializedAccSpec) (ix : Bytes)
    (b : Slots) (ctx width : Ptr) (w : Book) : Prop where
  linked : ReleaseBalance.Linked s t u i specs ix b ctx w.p w.m w.x
  resolved : Resolved w
  member : ReleaseNext.Input u b ctx width w
  quiet : traceOf u = traceOf s
  unchanged : ∀ j : Ptr, ctx.toNat+432 ≤ j.toNat → u.mem j = s.mem j
  destination : ∀ left right, w.amount (CashDecoded.amount ix) left right →
    TickAfter.held w.p = true → ReleaseNext.Destination u b ctx left width w
  tail : ∀ left right v, w.amount (CashDecoded.amount ix) left right →
    ReleaseBalance.after b ctx left u = .ok () v →
    ∃ mode, ReleaseFlow.Input v b ctx (w.plan left) mode w.o w.m w.p w.l w.keys w.x

variable (h : Input s t u i specs ix b ctx width w)
include h

theorem forward (pay : w.amount (CashDecoded.amount ix) left right)
    (arrive : ReleaseBalance.after b ctx left u = .ok () v) :
    TickAfter.held w.p = true ∧ traceOf v = traceOf s ∧
    ∀ j : Ptr, ctx.toNat+432 ≤ j.toNat → v.mem j = s.mem j := by
  have go := ((TickAfter.decision h.member.data).mp arrive).1
  obtain ⟨y,step⟩ := ReleaseArrival.next h.resolved h.member pay go (h.destination _ _ pay go)
  have op := step.op
  rw [arrive] at op
  split at op
  · contradiction
  cases op
  exact ⟨go,step.quiet.trans h.quiet,fun j ge => (step.keep j ge).trans (h.unchanged j ge)⟩

theorem backward (pay : w.amount (CashDecoded.amount ix) left right)
    (go : TickAfter.held w.p = true) (inc : Transfer.next (word w.record 108) = some seq) :
    ∃ v, ReleaseBalance.after b ctx left u = .ok () v := by
  have neq : word w.record 108 ≠ 0xffffffffffffffff := by
    intro eq
    rw [eq,show Transfer.next 0xffffffffffffffff = none by decide] at inc
    contradiction
  obtain ⟨v,step⟩ := ReleaseArrival.next h.resolved h.member pay go (h.destination _ _ pay go)
  exact ⟨v,by rw [step.op,ite_eq_right neq]⟩

theorem admitted (ok : Venue.Release.dispatch w.e ix w.accounts = some res) :
    ∃ post, Release.entry i s = .ok () post := by
  obtain ⟨left,right,c,stage,j,k,l,⟨held,pay,allow⟩,_⟩ := (ReleaseDispatch.spec h.resolved h.linked.req).mp ok
  obtain ⟨v,step⟩ := backward h pay held allow.2.2.2.1
  obtain ⟨mode,input⟩ := h.tail left right v pay step
  obtain ⟨post,done⟩ := (ReleaseFlowTail.decision input (CashDecoded.amount ix) left right).mpr
    ⟨c,stage,j,k,l,allow⟩
  exact ⟨post,(ReleaseBalance.entry h.linked).mpr ⟨left,right,v,pay,step,done⟩⟩

end Program.ReleaseBridge
