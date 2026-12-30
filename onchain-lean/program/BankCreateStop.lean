import BankCreateReturn

namespace Program.BankCreateStop
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open CreateSingle CreateBank CreateInvoke
variable {args : SvmState} {g d sys pid buf count space : Ptr}
    {e : Env} {o dst system : Raw} {seeds : List Bytes}
    (h : Mapping s args g d sys pid buf count space e o dst system seeds)
open BankCreateAttempt BankCreateReturn

def Before (s args : SvmState) (g d sys pid buf count code : Ptr) (post : SvmState) :=
  Create.fresh g d sys s = .err code post ∨
    (Create.fresh g d sys s = .ok () s ∧ Create.find d pid buf count args = .err code post)

def Stop (s args : SvmState) (g d sys pid buf count space : Ptr) (e : Env)
    (o dst system : Raw) (seeds : List Bytes) (code : Ptr) (post : SvmState) :=
  (¬ Addressed e o dst system seeds ∧ Before s args g d sys pid buf count code post) ∨
  (Addressed e o dst system seeds ∧ funds s g < cost s space ∧
    ∃ b t w ix fee, Attempt s args g d sys pid buf count space b t w ix fee ∧
      Reverted ix buf w code post ∧ Create.invoke g d sys pid space buf t = .err code post)

include h in
theorem stopped (no : ¬ (Addressed e o dst system seeds ∧ cost s space ≤ funds s g)) :
    ∃ code post, Stop s args g d sys pid buf count space e o dst system seeds code post := by
  by_cases good : Addressed e o dst system seeds
  · have short := Nat.lt_of_not_ge (fun le => no ⟨good,le⟩)
    obtain ⟨b,t,w,ix,fee,a⟩ := (reaches h).mpr good
    obtain ⟨code,post,fail,err⟩ := failed a short
    exact ⟨code,post,.inr ⟨good,short,b,t,w,ix,fee,a,fail,err⟩⟩
  cases fresh : Create.fresh g d sys s with
  | err code post => exact ⟨code,post,.inl ⟨good,.inl fresh⟩⟩
  | ok z mid =>
    cases z
    obtain ⟨ready,rfl⟩ := (CreateFresh.fresh h.input).mp fresh
    cases find : Create.find d pid buf count args with
    | err code post => exact ⟨code,post,.inl ⟨good,.inr ⟨fresh,find⟩⟩⟩
    | ok b post =>
      have key := ((CreateFind.returned h.room h.small h.image b post).mp find).1
      exact False.elim (good ⟨ready,b,h.derives.trans key⟩)

end Program.BankCreateStop
