import FundDepth

namespace Program.FundSpec
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage WideMemory Epoch OwnerEvents FundDepth

/-! Both directions of success, and the postcondition of every successful run.
The continuation can rely on the admission rule and the first postcondition. -/
structure Spec (s : SvmState) (op : SolanaM Unit) (ok : Prop) (effect : SvmState → Prop) : Prop where
  complete : ok → ∃ t, op s = .ok () t
  committed : ∀ {t}, op s = .ok () t → ok ∧ effect t

variable {s t : SvmState} {op next : SolanaM Unit} {P Q : Prop} {F G : SvmState → Prop}

theorem build (ok : op s = .ok () t) (post : F t) : Spec s op True F := by
  refine ⟨fun _ => ⟨t,ok⟩,?_⟩
  intro u run
  rw [ok] at run
  cases run
  exact ⟨trivial,post⟩

theorem check (s : SvmState) (b : Bool) (err : UInt64) (eq : b = true ↔ P) :
    Spec s (SolanaM.require b err) P (fun t => t = s) := by
  exact ⟨fun h => ⟨s,(require_ok_iff ..).mpr ⟨eq.mpr h,rfl⟩⟩,fun run =>
    ⟨eq.mp ((require_ok_iff ..).mp run).1,((require_ok_iff ..).mp run).2⟩⟩

theorem Spec.seq (first : Spec s op P F)
    (last : ∀ t, P → F t → Spec t next Q G) :
    Spec s (do op;next) (P ∧ Q) G := by
  constructor
  · rintro ⟨p,q⟩
    obtain ⟨u,left⟩ := first.complete p
    obtain ⟨v,right⟩ := (last u p (first.committed left).2).complete q
    exact ⟨v,(bind_ok_iff ..).mpr ⟨(),u,left,right⟩⟩
  · intro v h
    rw [bind_ok_iff,OwnerContext.one] at h
    obtain ⟨u,left,right⟩ := h
    obtain ⟨p,f⟩ := first.committed left
    obtain ⟨q,g⟩ := (last u p f).committed right
    exact ⟨⟨p,q⟩,g⟩

theorem Spec.map (h : Spec s op P F) (eq : Q ↔ P) (post : ∀ t, P → F t → G t) :
    Spec s op Q G := by
  refine ⟨fun q => h.complete (eq.mp q),?_⟩
  intro t ok
  obtain ⟨p,f⟩ := h.committed ok
  exact ⟨eq.mpr p,post t p f⟩

theorem skip (run : op s = .ok () t) (last : Spec t next P G) :
    Spec s (do op;next) P G := by
  constructor
  · intro p
    obtain ⟨u,h⟩ := last.complete p
    exact ⟨u,(bind_ok_iff ..).mpr ⟨(),_,run,h⟩⟩
  · intro u h
    rw [bind_ok_iff,OwnerContext.one] at h
    obtain ⟨v,first,second⟩ := h
    rw [run] at first
    cases first
    exact last.committed second

theorem requireThen {b : Bool} {err : UInt64} (eq : b = true ↔ P)
    (last : P → Spec s next Q G) :
    Spec s (do SolanaM.require b err;next) (P ∧ Q) G :=
  (check s b err eq).seq (by rintro _ h rfl;exact last h)

theorem loadThen {α : Type} {v : α} {read : SolanaM α} {k : α → SolanaM Unit}
    (run : read s = .ok v t) (last : Spec t (k v) P G) :
    Spec s (read >>= k) P G := by
  constructor
  · intro p
    obtain ⟨u,h⟩ := last.complete p
    exact ⟨u,(bind_ok_iff ..).mpr ⟨v,_,run,h⟩⟩
  · intro u h
    obtain ⟨w,m,first,second⟩ := (bind_ok_iff ..).mp h
    rw [run] at first
    cases first
    exact last.committed second

theorem wordThen {p i : Ptr} {k : UInt64 → SolanaM Unit}
    (h : Spec s (k (s.readU64 (p+i))) P G) : Spec s (loadU64 p i >>= k) P G :=
  loadThen rfl h

end Program.FundSpec
