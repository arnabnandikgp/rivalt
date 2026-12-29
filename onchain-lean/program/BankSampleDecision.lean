import BankSampleLink

namespace Program.BankSampleDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundSampleAdmission FundSampleRoute
open GovernInput GovernLookup BankObserved BankOriginal OwnerScratch GovernCheck
variable {s t u v : SvmState} {p q len pid mp fp xp : Ptr} {xs ys : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {post : Raw} {log : Bytes}
open BankSampleForm
open BankSampleRuntime
open BankSampleLink

def Rule (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (post : Raw) (log : Bytes) :=
  let y := inputRows s p xs
  Allowed e y ∧ Governance.role e y.d y.b = true ∧ FundContext.Ready y.a y.f y.x ∧
    FundingWire.sample e y.r y.m y.st y.b y.a y.f y.x (message s p xs len) = some (post,log)

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) :=
  Selected len (message s p xs len) ∧ BankAlias.Distinct keys xs.length ∧
    ∃ out event, Rule s p xs len e out event

structure Result (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (post : Raw) (log : Bytes) (width : Ptr := 168) : Prop where
  preserved : BankRetain.Preserved s t p xs width (fun i => i = 7)
  accumulator : (row t p xs 7).data = post.data
  event : traceOf t = traceOf (OwnerTriple.logged s [log])

theorem result (tab : Table s p xs len) (b : Body xs (receiver s p xs len)) (n : xs.length = 8)
    (effect : FundSampleFinish.Effect s t (AccountView.dataPtr (slots p xs len).x) post log) :
    Result s t p xs post log len := by
  refine ⟨BankRetain.preserve tab ?_,
    BankActivePost.atRow effect.data (effect.size.trans b.accumulator.width.symm),effect.trace⟩
  intro k hi outside
  have acc := outside 7 (by omega) rfl
  rw [b.accumulator.width] at acc
  exact effect.keep k hi acc

variable (h : Sampler s p xs len e keys) (cfg : Configured s p xs len) (n : xs.length = 8)
include h cfg n

theorem accepted (ok : Fund.entry p s = .ok () t) :
    Selected len (message s p xs len) ∧ BankAlias.Distinct keys xs.length ∧
      ∃ out event, Rule s p xs len e out event ∧ Result s t p xs out event := by
  have sel : Selected len (message s p xs len) := by
    apply Classical.byContradiction
    intro no
    rw [malformed h.serialized n no] at ok
    contradiction
  have size := sel.1
  subst len
  have op := FundSampleRoute.route h.serialized.wire n (BankWire.length ..) sel.2
    (BankLayout.instruction h.serialized.wire h.serialized.low).2.1
  have body := BankSampleBody.required h.serialized n (clock h) (op.symm.trans ok)
  have bound := cfg n sel body
  have dist := (BankAlias.distinct h.canonical).mp (BankSampleForm.distinct n body)
  obtain ⟨out,event,host,effect⟩ := FundSampleEntry.committed (linked h n sel body bound) ok
  exact ⟨sel,dist,out,event,
    (FundSampleWire.host sel.2 (BankWire.length ..) e (inputRows s p xs) bound out event).mp host,
    result (table h n body) body n effect⟩

theorem iff_request : (∃ t, Fund.entry p s = .ok () t) ↔ Request s p xs len e keys := by
  constructor
  · rintro ⟨_,ok⟩
    obtain ⟨sel,dist,out,event,rule,_⟩ := accepted h cfg n ok
    exact ⟨sel,dist,out,event,rule⟩
  · rintro ⟨sel,dist,out,event,rule⟩
    have size := sel.1
    subst len
    have body := BankSampleBody.allowed h.id ((BankAlias.distinct h.canonical).mpr dist) n rule.1 rule.2.1
    have bound := cfg n sel body
    exact (FundSampleEntry.accepted (linked h n sel body bound)).mpr
      ⟨out,event,(FundSampleWire.host sel.2 (BankWire.length ..) e (inputRows s p xs)
        bound out event).mpr rule⟩

theorem rollback (no : ¬ Request s p xs len e keys) :
    ∃ code scratch, Fund.entry p s = .err code scratch ∧ OwnerReceipt.visible s (Fund.entry p s) = s :=
  BankShape.rollback (fun ok => no ((iff_request h cfg n).mp ok))

end Program.BankSampleDecision
