import FundSampleInput

namespace Program.FundSampleEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck FundSampleAdmission FundSampleRoute FundSampleClock FundSampleWire FundSampleInput

/-! Sampling changes only the accumulator and emits one event.
A failed instruction uses the transaction rollback projection. -/
def Effects (s post : SvmState) (p : Slots) (e : Env) (y : Rows) (ix : Bytes) :=
  ∃ out log, Host e ix y out log ∧ FundSampleFinish.Effect s post (AccountView.dataPtr p.x) out log

section
variable {s post : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {p : Slots}
    {e : Env} {y : Rows} {ix : Bytes} {out : Raw} {log : Bytes}
    {size : Ptr} (h : Linked s i xs p e y ix size)

include h in
theorem committedAt (ok : execute p s = .ok () post) : Effects s post p e y ix := by
  obtain ⟨t,check,v,sign,last⟩ := (executeAt h post).mp ok
  have first := admission h
  have yes := first.iff.mp ⟨_,check⟩
  have rd := FundSampleClock.read h.runtime (first.frame t check)
  have second := signerSpec h.im h.runtime rd (h.role t check)
  obtain ⟨auth,permission⟩ := second.iff.mp ⟨_,sign⟩
  obtain ⟨input,frame⟩ := inputs h yes rd (second.frame v sign)
  obtain ⟨ready,a,b,result,effect⟩ := FundSampleTransition.committed input permission last
  exact ⟨a,b,(host h.head h.len e y h.cfg a b).mpr ⟨yes,auth,ready,result⟩,frame.finish effect⟩

include h in
theorem completeAt (ok : Host e ix y out log) :
    ∃ post, execute p s = .ok () post ∧
      FundSampleFinish.Effect s post (AccountView.dataPtr p.x) out log := by
  obtain ⟨yes,auth,ready,result⟩ := (host h.head h.len e y h.cfg out log).mp ok
  have first := admission h
  obtain ⟨t,check⟩ := first.iff.mpr yes
  have rd := FundSampleClock.read h.runtime (first.frame t check)
  have second := signerSpec h.im h.runtime rd (h.role t check)
  have permission := ((FundSampleHost.host e _ _ _ _ _ _ _ _ _ rd.value.now _ _).mp result).1
  obtain ⟨v,sign⟩ := second.iff.mpr ⟨auth,permission⟩
  obtain ⟨input,frame⟩ := inputs h yes rd (second.frame v sign)
  obtain ⟨_,u,last,effect⟩ := FundSampleTransition.complete input ready result
  exact ⟨u,(executeAt h u).mpr ⟨t,check,v,sign,last⟩,frame.finish effect⟩

end

variable {s post : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {p : Slots}
    {e : Env} {y : Rows} {ix : Bytes} {out : Raw} {log : Bytes}
    (h : Linked s i xs p e y ix)

include h in
theorem committed (ok : Fund.entry i s = .ok () post) : Effects s post p e y ix := by
  rw [route h.serialized h.count h.len h.head h.bytes,h.atSlots] at ok
  exact committedAt h ok

include h in
theorem complete (ok : Host e ix y out log) :
    ∃ post, Fund.entry i s = .ok () post ∧
      FundSampleFinish.Effect s post (AccountView.dataPtr p.x) out log := by
  rw [route h.serialized h.count h.len h.head h.bytes,h.atSlots]
  exact completeAt h ok

include h in
theorem accepted :
    (∃ t, Fund.entry i s = .ok () t) ↔ ∃ a b, Host e ix y a b := by
  constructor
  · rintro ⟨t,ok⟩
    obtain ⟨a,b,yes,_⟩ := committed h ok
    exact ⟨a,b,yes⟩
  · rintro ⟨a,b,yes⟩
    obtain ⟨t,ok,_⟩ := complete h yes
    exact ⟨t,ok⟩

def Receipt (s : SvmState) (p : Slots) (e : Env) (y : Rows) (ix : Bytes) (op : SvmStep Unit) :=
  match op with
  | .err _ _ => (¬ ∃ a b, Host e ix y a b) ∧ OwnerReceipt.visible s op = s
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

end Program.FundSampleEntry
