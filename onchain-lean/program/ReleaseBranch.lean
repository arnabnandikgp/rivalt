import ReleaseContinuity

namespace Program.ReleaseBranch
open LeanSVM LeanSVM.Verify Venue Wire CashWire Governance OwnerImage OwnerEvents ReleaseRoute TickPath

/-! One common continuation for all membership modes. The indexed
case reserves both page windows beyond the fixed accounts. -/
structure Plan where
  e : Env
  domain : Raw
  layout : Raw
  record : Raw
  xs : List Raw
  x : Venue.Tick.Member
  y : Venue.Tick.Member
  orders : Bool

def Plan.migration (z : Plan) := Venue.Tick.migrate z.e z.layout z.record z.xs z.x z.y z.orders
def Plan.event (z : Plan) (seq : Ptr) (out : Venue.Tick.Change) :=
  Venue.Release.changeLog z.domain z.layout z.record seq z.x z.y out.location

inductive Mode where
  | indexed (a b : Site) (cap : Ptr)
  | inactive

def Mode.cost : Mode → Nat
  | .indexed .. => 704
  | .inactive => 256

def Mode.Input (mode : Mode) (s : SvmState) (b : Slots) (ctx : Ptr) (z : Plan) : Prop :=
  match mode with
  | .indexed a dest cap =>
    z.orders = false ∧ z.x = a.x ∧ z.y = dest.x ∧
    (AccountView.dataPtr b.ledger).toNat+76 ≤ a.p.toNat ∧
    (AccountView.dataPtr b.ledger).toNat+76 ≤ dest.p.toNat ∧
    ReleaseLive.Input s ctx (AccountView.dataPtr b.layout) (AccountView.dataPtr b.record)
      cap z.e z.domain z.layout z.record z.xs a dest
  | .inactive =>
    ReleaseInactive.Input s ctx (AccountView.dataPtr b.record) z.domain z.layout z.record z.x z.y z.orders

def Mode.pages (mode : Mode) (t : SvmState) (z : Plan) (out : Venue.Tick.Change) : Prop :=
  match mode with
  | .indexed a b cap =>
    ∃ c d, RiskWire.lookup out.pages a.raw.account.key = some (source a b c d) ∧
      RiskWire.lookup out.pages b.raw.account.key = some (final a b c d) ∧
      (∀ k, k ≠ a.raw.account.key → k ≠ b.raw.account.key →
        RiskWire.lookup out.pages k = RiskWire.lookup z.xs k) ∧
      BytesAt t a.p (source a b c d).data ∧ BytesAt t b.p (final a b c d).data ∧
      TickAccounting.Balance a b c d (TickRule.generation z.record) cap
  | .inactive => out.pages = z.xs ∧ out.used = []

def Mode.outside (mode : Mode) (j : Ptr) : Prop :=
  match mode with
  | .indexed a b _ => TickPatch.outside a.p a.loc.offset j ∧ TickPatch.outside b.p b.loc.offset j
  | .inactive => True

def run (b : Slots) (ctx : Ptr) :=
  ReleaseIndexed.run ctx (AccountView.dataPtr b.layout) (AccountView.dataPtr b.record)

structure Post (s t : SvmState) (b : Slots) (ctx : Ptr) (z : Plan) (mode : Mode)
    (seq : Ptr) (out : Venue.Tick.Change) : Prop where
  pages : mode.pages t z out
  record : BytesAt t (AccountView.dataPtr b.record) (ReleaseRevision.record z.record out.location seq).data
  trace : traceOf t = traceOf (OwnerTriple.logged s [z.event seq out])
  level : t.stackSp.toNat+mode.cost = s.stackSp.toNat
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → mode.outside j →
    ¬ inSpanNat (ctx+328+19) 8 j → ¬ inSpanNat (AccountView.dataPtr b.record) 124 j → t.mem j = s.mem j

variable {s t : SvmState} {b : Slots} {ctx : Ptr} {z : Plan} {mode : Mode}
    (h : mode.Input s b ctx z)

include h in
theorem decision :
    (∃ t, run b ctx s = .ok () t) ↔
      (∃ out, z.migration = some out) ∧ ∃ seq, Transfer.next (word z.record 108) = some seq := by
  cases mode with
  | indexed a dest cap =>
    obtain ⟨no,x,y,_,_,ih⟩ := h
    rw [Plan.migration,no,x,y]
    exact ReleaseIndexed.decision ih
  | inactive =>
    have ih : ReleaseInactive.Input s ctx (AccountView.dataPtr b.record)
        z.domain z.layout z.record z.x z.y z.orders := h
    constructor
    · rintro ⟨t,op⟩
      refine ⟨⟨_,TickRule.inactive ih.link ih.pending ih.flat z.e z.xs⟩,?_⟩
      cases eq : Transfer.next (word z.record 108) with
      | some seq => exact ⟨seq,rfl⟩
      | none =>
        obtain ⟨u,fail,_⟩ := ReleaseInactive.exhausted ih (AccountView.dataPtr b.layout) eq
        unfold run at op
        rw [fail] at op
        contradiction
    · rintro ⟨_,seq,yes⟩
      obtain ⟨_,u,op,_⟩ := ReleaseInactive.receipt ih (AccountView.dataPtr b.layout) yes z.e z.xs
      exact ⟨u,op⟩

include h in
theorem receipt (op : run b ctx s = .ok () t) :
    ∃ out seq, z.migration = some out ∧ Transfer.next (word z.record 108) = some seq ∧
      Post s t b ctx z mode seq out := by
  obtain ⟨seq,yes⟩ := ((decision h).mp ⟨t,op⟩).2
  cases mode with
  | indexed a dest cap =>
    obtain ⟨no,x,y,_,_,ih⟩ := h
    obtain ⟨out,k,c,d,mig,rev,p⟩ := ReleaseIndexed.receipt ih op
    exact ⟨out,k,by rw [Plan.migration,no,x,y];exact mig,rev,⟨c,d,p.left,p.right,p.other,p.origin,
      p.destination,p.balance⟩,p.record,by rw [Plan.event,x,y];exact p.trace,p.level,
      fun j ge ab => p.keep j ge ab.1 ab.2⟩
  | inactive =>
    obtain ⟨mig,u,ok,image,trace,level,keep⟩ :=
      ReleaseInactive.receipt h (AccountView.dataPtr b.layout) yes z.e z.xs
    have eq := (SvmStep.ok.inj (op.symm.trans ok)).2
    subst u
    exact ⟨_,seq,mig,yes,⟨rfl,rfl⟩,image,trace,level,fun j ge _ _ => keep j ge⟩

end Program.ReleaseBranch
