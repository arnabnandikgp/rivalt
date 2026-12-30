import BankSampleAccess

namespace Program.BankSampleSigned
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTable BankAuthority Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {v w : SvmState} {code : Ptr}
open BankSampleLayout FundSampleRoute BankSampleForm BankObserved
open BankSampleDecision (Rule Result)
variable {out : Raw} {event : Bytes}
open BankSampleAccess
variable (h : Runtime s p xs len e keys) (cfg : Configured s p xs len)
    (sel : (message s p xs len).take 8 = tag)

/- The 168-byte report is read from the signed input. The actual length
controls the receiver pointer and the extent of the preserved message. -/
def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) :=
  (message s p xs len).take 8 = tag ∧ Fits xs len ∧ BankAlias.Distinct keys xs.length ∧
    ∃ out event, Rule s p xs 168 e out event

def Effects (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) :=
  ∃ out event, Rule s p xs 168 e out event ∧
    FundSampleWire.Host e (FundingWire.arguments (message s p xs len)) (inputRows s p xs) out event ∧
    Result s t p xs out event len

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) (step : SvmStep Unit) :=
  match step with
  | .ok _ post => Request s p xs len e keys ∧ Effects s post p xs len e
  | .err _ scratch => ¬ Request s p xs len e keys ∧ traceOf scratch = traceOf s ∧
      OwnerReceipt.visible s step = s

include h cfg sel

theorem accepted (ok : FundWire.entry p s = .ok () t) :
    Request s p xs len e keys ∧ Effects s t p xs len e := by
  have fits : Fits xs len := by
    apply Classical.byContradiction
    intro no
    obtain ⟨_,_,err,_⟩ := mismatch h.serialized sel no
    rw [err] at ok
    contradiction
  rw [BankSampleLayout.route h.serialized sel fits] at ok
  have b := BankSampleBody.required h.serialized fits.1 (clock h) ok
  have bound := cfg fits b
  have dist := (BankAlias.distinct h.canonical).mp (BankSampleForm.distinct fits.1 b)
  have l := link h sel fits b bound
  obtain ⟨out,event,host,effect⟩ := FundSampleEntry.committedAt l ok
  have rule := (FundSampleWire.host l.head l.len e (inputRows s p xs) bound out event).mp host
  rw [payload h sel fits] at host
  exact ⟨⟨sel,fits,dist,out,event,rule⟩,out,event,rule,host,
    BankSampleDecision.result (table h fits b) b fits.1 effect⟩

theorem decision : (∃ t, FundWire.entry p s = .ok () t) ↔ Request s p xs len e keys := by
  constructor
  · rintro ⟨_,ok⟩
    exact (accepted h cfg sel ok).1
  · rintro ⟨_,fits,dist,out,event,rule⟩
    have b := BankSampleBody.allowed h.id ((BankAlias.distinct h.canonical).mpr dist) fits.1 rule.1 rule.2.1
    have bound := cfg fits b
    have l := link h sel fits b bound
    obtain ⟨post,ok,_⟩ := FundSampleEntry.completeAt l
      ((FundSampleWire.host l.head l.len e (inputRows s p xs) bound out event).mpr rule)
    rw [BankSampleLayout.route h.serialized sel fits]
    exact ⟨post,ok⟩

omit cfg in
theorem quiet (err : FundWire.entry p s = .err code t) : traceOf t = traceOf s := by
  by_cases fits : Fits xs len
  · rw [BankSampleLayout.route h.serialized sel fits] at err
    exact BankSamplePublish.quiet _ _ _ _ err
  obtain ⟨_,_,fail,same⟩ := mismatch h.serialized sel fits
  rw [err] at fail
  cases fail
  exact same

theorem refused : (¬ Request s p xs len e keys) ↔
    ∃ c v, FundWire.entry p s = .err c v ∧ traceOf v = traceOf s ∧ OwnerReceipt.visible s (FundWire.entry p s) = s := by
  rw [← decision h cfg sel]
  constructor
  · intro no
    obtain ⟨c,v,err,old⟩ := BankShape.rollback no
    exact ⟨c,v,err,quiet h sel err,old⟩
  · rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
    rw [err] at ok
    contradiction

theorem complete : Receipt s p xs len e keys (FundWire.entry p s) := by
  cases step : FundWire.entry p s with
  | ok r t => cases r;exact accepted h cfg sel step
  | err c t =>
    have same := quiet h sel step
    exact ⟨(refused h cfg sel).mpr ⟨c,t,step,same,by rw [step];rfl⟩,same,rfl⟩

end Program.BankSampleSigned
