import BankFundingLate

namespace Program.BankFundingRefusal
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open CreateBank CreateSingle BankCreateAttempt BankCreateStop ObserveFundBank ObserveFundRoute
variable {xs : List SerializedAccSpec} {e : Env} {o protocol d st sys : Raw}
    {z : Slots} {n : Ptr} {ix : Bytes} {post : SvmState}
    (link : ObserveFundEntry.Linked s p xs z n e o protocol d m st a f x sys ix)
open BankFundingPrefix BankFundingStop BankFundingLate BankSetupStop

def Refusal (s : SvmState) (z : Slots) (n : Ptr) (e : Env)
    (o protocol d m st a f x sys : Raw) (ix : Bytes) (code : Ptr) (post : SvmState) :=
  (¬ ObserveAccess.Authorized e o protocol d m st ∧ auth z s = .err code post) ∨
  (ObserveAccess.Authorized e o protocol d m st ∧ ∃ t, auth z s = .ok () t ∧
    ((¬ Charge s z e o m f sys false ∧ Failed t z.g z.m z.f z.sys z.pid e o m f sys false code post) ∨
    (Charge s z e o m f sys false ∧ ∃ w b, ObserveFundBank.fund z t = .ok () w ∧
      ObserveFundRecord.Created t w z.g z.f z.pid e o m f sys false b ∧
      ((¬ Charge s z e o m x sys true ∧ Failed w z.g z.m z.acc z.sys z.pid e o m x sys true code post) ∨
      (Charge s z e o m x sys true ∧ ∃ u, accumulator z w = .ok () u ∧
        (∃ i j, Paid t u z e o m f x sys i j) ∧ Late u z n e d m st a ix code post)))))

include link in
theorem refused (err : ObserveSetup.entry p s = .err code post) :
    Refusal s z n e o protocol d m st a f x sys ix code post ∧
      OwnerReceipt.visible s (ObserveSetup.entry p s) = s := by
  refine ⟨?_,by rw [err];rfl⟩
  have rule := (ObserveAccess.authorized link.admin 6007).iff
  cases authStep : auth z s with
  | err c v =>
    rw [route link.serialized link.wide link.count link.form link.bytes,link.eq,execute] at err
    simp only [Bind.bind,SolanaM.bind,authStep] at err
    cases err
    refine .inl ⟨?_,authStep⟩
    intro yes
    obtain ⟨_,ok⟩ := rule.mpr yes
    unfold auth at authStep
    rw [authStep] at ok
    contradiction
  | ok r t =>
    cases r
    refine .inr ⟨rule.mp ⟨t,authStep⟩,t,authStep,?_⟩
    by_cases left : Charge s z e o m f sys false
    · obtain ⟨w,one⟩ := (first link authStep).mpr left
      obtain ⟨b,created⟩ := ObserveFundRecord.created (link.bank t authStep).first one
      refine .inr ⟨left,w,b,one,created,?_⟩
      by_cases right : Charge s z e o m x sys true
      · obtain ⟨u,two⟩ := (second link authStep one).mpr right
        exact .inr ⟨right,u,two,afterBoth link authStep ⟨w,one,two⟩ err⟩
      · obtain ⟨_,_,stop,eq⟩ := stopSecond link authStep one right
        rw [err] at eq
        cases eq
        exact .inl ⟨right,stop⟩
    · obtain ⟨_,_,stop,eq⟩ := stopFirst link authStep left
      rw [err] at eq
      cases eq
      exact .inl ⟨left,stop⟩

end Program.BankFundingRefusal
