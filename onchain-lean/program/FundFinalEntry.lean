import FundFinalInput

namespace Program.FundFinalEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck FundFinalAdmission FundFinalRoute FundFinalWire FundFinalInput

/-! The five-account entry has a unique host receipt. On failure,
visibility follows the transaction rollback projection. -/
def Effects (s post : SvmState) (p : Slots) (e : Env) (y : Rows) (ix : Bytes) :=
  ∃ out, Host e ix y out ∧ Effect s post p out

section
variable {s post : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {p : Slots}
    {e : Env} {y : Rows} {ix : Bytes} {out : FundingWire.Final} {size : Ptr} (h : Linked s i xs p e y ix size)

include h in
theorem committedAt (ok : execute p s = .ok () post) : Effects s post p e y ix := by
  obtain ⟨t,pre,step⟩ := (splitRun s post p).mp ok
  have allowed := (admission h).iff.mp ⟨_,pre⟩
  obtain ⟨valid,effect⟩ := (executeStep h pre).committed step
  exact ⟨_,(host h.head h.len e y h.cfg _).mpr ⟨allowed,valid,rfl⟩,effect⟩

include h in
theorem completeAt (ok : Host e ix y out) :
    ∃ post, execute p s = .ok () post ∧ Effect s post p out := by
  obtain ⟨allowed,valid,rfl⟩ := (host h.head h.len e y h.cfg out).mp ok
  obtain ⟨t,pre⟩ := (admission h).iff.mpr allowed
  have proof := executeStep h pre
  obtain ⟨u,step⟩ := proof.complete valid
  exact ⟨u,(splitRun s u p).mpr ⟨t,pre,step⟩,(proof.committed step).2⟩

end

variable {s post : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {p : Slots}
    {e : Env} {y : Rows} {ix : Bytes} {out : FundingWire.Final} (h : Linked s i xs p e y ix)

include h in
theorem committed (ok : Fund.entry i s = .ok () post) : Effects s post p e y ix := by
  rw [route h.serialized h.count h.len h.head h.bytes,h.atSlots] at ok
  exact committedAt h ok

include h in
theorem complete (ok : Host e ix y out) :
    ∃ post, Fund.entry i s = .ok () post ∧ Effect s post p out := by
  rw [route h.serialized h.count h.len h.head h.bytes,h.atSlots]
  exact completeAt h ok

include h in
theorem accepted : (∃ t, Fund.entry i s = .ok () t) ↔ ∃ out, Host e ix y out := by
  constructor
  · rintro ⟨_,ok⟩
    obtain ⟨z,yes,_⟩ := committed h ok
    exact ⟨z,yes⟩
  · rintro ⟨_,yes⟩
    obtain ⟨t,ok,_⟩ := complete h yes
    exact ⟨t,ok⟩

def Receipt (s : SvmState) (p : Slots) (e : Env) (y : Rows) (ix : Bytes) (op : SvmStep Unit) :=
  match op with
  | .err _ _ => (¬ ∃ out, Host e ix y out) ∧ OwnerReceipt.visible s op = s
  | .ok _ t => Effects s t p e y ix

include h in
theorem receipt : Receipt s p e y ix (Fund.entry i s) := by
  cases op : Fund.entry i s with
  | ok k t => cases k;exact committed h op
  | err code t =>
    refine ⟨?_,rfl⟩
    intro yes
    obtain ⟨u,ok⟩ := (accepted h).mpr yes
    rw [op] at ok
    contradiction

end Program.FundFinalEntry
