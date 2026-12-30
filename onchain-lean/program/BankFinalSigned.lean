import BankFinalAccess
import BankSampleSigned

namespace Program.BankFinalSigned
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTable BankAuthority Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {v w : SvmState} {code : Ptr}
open BankFinalLayout FundFinalRoute BankFinalBody BankObserved BankFinalize
variable {out : FundingWire.Final}
open BankFinalAccess
variable (h : Runtime s p xs len e keys) (cfg : Configured s p xs len)
    (sel : (message s p xs len).take 8 = tag)

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) :=
  (message s p xs len).take 8 = tag ∧ Fits xs len ∧ BankAlias.Distinct keys xs.length ∧
    FundFinalAdmission.Allowed e (rows s p xs) ∧ FundFinalWire.Valid e (message s p xs 16) (rows s p xs)

def Effects (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) :=
  let out := FundFinalWire.output e (rows s p xs)
  FundFinalWire.Host e (FundingWire.arguments (message s p xs len)) (rows s p xs) out ∧
  BankFinalizeEpoch.Progress s t p xs ∧ BankFinalizeResult.Result s t p xs out len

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
  rw [BankFinalLayout.route h.serialized sel fits] at ok
  obtain ⟨_,check,_⟩ := (splitRun ..).mp ok
  have b := required h.serialized (by have := h.room;omega) fits.1 check
  have bound := cfg fits b
  have dist := (BankAlias.distinct h.canonical).mp (BankFinalBody.distinct fits.1 b)
  have l := link h sel fits b bound
  obtain ⟨out,host,effect⟩ := FundFinalEntry.committedAt l ok
  obtain ⟨yes,valid,rfl⟩ := (FundFinalWire.host l.head l.len e (rows s p xs) bound out).mp host
  have result := BankFinalizeResult.result (input h sel fits b) effect
  have epoch := BankFinalizeEpoch.progressAt l host result
  rw [payload h sel fits] at host
  exact ⟨⟨sel,fits,dist,yes,valid⟩,host,epoch,result⟩

theorem decision : (∃ t, FundWire.entry p s = .ok () t) ↔ Request s p xs len e keys := by
  constructor
  · rintro ⟨_,ok⟩
    exact (accepted h cfg sel ok).1
  · rintro ⟨_,fits,dist,yes,valid⟩
    have b := BankFinalBody.allowed h.id ((BankAlias.distinct h.canonical).mpr dist) fits.1 yes
    have bound := cfg fits b
    have l := link h sel fits b bound
    obtain ⟨post,ok,_⟩ := FundFinalEntry.completeAt l
      ((FundFinalWire.host l.head l.len e (rows s p xs) bound _).mpr ⟨yes,valid,rfl⟩)
    rw [BankFinalLayout.route h.serialized sel fits]
    exact ⟨post,ok⟩

theorem quiet (err : FundWire.entry p s = .err code t) : traceOf t = traceOf s := by
  by_cases fits : Fits xs len
  · rw [BankFinalLayout.route h.serialized sel fits] at err
    exact BankFinalAccess.quiet h sel fits cfg _ _ err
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
    exact ⟨c,v,err,quiet h cfg sel err,old⟩
  · rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
    rw [err] at ok
    contradiction

theorem complete : Receipt s p xs len e keys (FundWire.entry p s) := by
  cases step : FundWire.entry p s with
  | ok r t => cases r;exact accepted h cfg sel step
  | err c t =>
    have same := quiet h cfg sel step
    exact ⟨(refused h cfg sel).mpr ⟨c,t,step,same,by rw [step];rfl⟩,same,rfl⟩

end Program.BankFinalSigned
