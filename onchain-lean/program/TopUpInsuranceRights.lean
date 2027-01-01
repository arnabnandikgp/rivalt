import TopUpInsuranceAttempt
import TopUpInsuranceFunds

namespace Program.TopUpInsuranceRights
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open TopUpInsuranceRule
variable {s t u z post : SvmState} {p len n pid : Ptr} {xs : List SerializedAccSpec}
    {rt : StartRule.Runtime} {b : Bundle} {rest input out : List Row} {msg : Bytes}
open TopUpInsuranceWire (slots resolve identify move)
open TopUpInsuranceAlias (many bundleRows splitSlots)
open TopUpInsuranceToken (Stack)
open TopUpInsuranceAddress (Service)
open TopUpInsuranceEffect (Written)
open MarketReservesInput (Reference)
open BankWire (message)
open GovernProof (Success)
variable {ev : Bytes}
open TopUpInsuranceSigned (Bank ids applied prepared)
open TopUpInsuranceToken (issue Return)
open TopUpInsuranceWire (Slots)
open TopUpInsuranceEffect (tail)
open TopUpInsuranceCredit (provisional)
open TopUpInsuranceAttempt (qty Enter Tried)
open TopUpInsuranceFunds (Exact)

/-- Late failures either occur in Token, or after an exact token
transfer when the sequence has been exhausted. Both roll back. -/
def Late (s t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (b : Bundle) : Prop :=
  let q := slots p xs len
  let n := qty s p len xs
  (¬pays b n ∧ ∃ code failed, issue q n t = .err code failed ∧
    TopUpInsurance.entry p s = .err code failed) ∨
  (pays b n ∧ ¬advances b ∧ ∃ z, issue q n t = .ok () z ∧ Return s z q b n ∧
    TopUpInsurance.entry p s = .err 6010 (provisional z q b n) ∧ (provisional z q b n).logs = s.logs)

theorem late (h : Bank s p len xs rt (rows b)) (enter : Enter s t p len xs b)
    (bad : attempt rt s.slot (message s p xs len) (rows b) = none) : Late s t p len xs b := by
  obtain ⟨req,ready,eq⟩ := TopUpInsuranceAttempt.path h enter
  have limit := req.2.2.2.2.2.2
  have actual : TopUpInsurance.entry p s =
      move (slots p xs len) (qty s p len xs) t := by
    rw [TopUpInsuranceMove.read ready.images ready.header ready.frame,
      CollectSequence.bind enter.2.2.2.2,eq]
  by_cases paid : pays b (qty s p len xs)
  · have stop : ¬ advances b := by
      intro yes
      have hit := (attempted (slot:=s.slot)).mpr ⟨⟨req,paid,yes⟩,rfl,rfl⟩
      rw [bad] at hit
      contradiction
    obtain ⟨z,call,ret,err,_,none⟩ := TopUpInsuranceMove.exhausted ready limit paid stop
    exact .inr ⟨paid,stop,z,call,ret,actual.trans err,none⟩
  · obtain ⟨code,failed,call,err,_⟩ := TopUpInsuranceMove.declined ready limit paid
    exact .inl ⟨paid,code,failed,call,actual.trans err⟩

theorem refusal (h : Bank s p len xs rt input)
    (bad : attempt rt s.slot (message s p xs len) input = none) :
    (∃ code failed, TopUpInsurance.entry p s = .err code failed) ∧
    OwnerReceipt.visible s (TopUpInsurance.entry p s) = s ∧
    ((called rt (message s p xs len) input = none ∧ ¬ Tried s p len xs input) ∨
      ∃ b t, input = rows b ∧ Enter s t p len xs b ∧ Late s t p len xs b) := by
  obtain ⟨code,failed,err,rollback⟩ := (TopUpInsuranceSigned.refused h).mp bad
  refine ⟨⟨code,failed,err⟩,rollback,?_⟩
  cases req : called rt (message s p xs len) input with
  | none =>
    left
    exact ⟨rfl,by rw [TopUpInsuranceAttempt.reached h,req];decide⟩
  | some cmd =>
    obtain ⟨b,rfl,payment,_⟩ := TopUpInsuranceAttempt.calledShape req
    obtain ⟨t,enter⟩ := TopUpInsuranceAttempt.entered h payment
    exact .inr ⟨b,t,rfl,enter,late h enter bad⟩

theorem receipt (h : Bank s p len xs rt input) (ok : TopUpInsurance.entry p s = .ok () t) :
    let msg := message s p xs len
    let n := amount msg
    let q := slots p xs len
    ∃ b, input = rows b ∧ approved rt msg b ∧
      called rt msg input = some (request b n) ∧
      attempt rt s.slot msg input = some (rows (result b n),event s.slot b n) ∧
      Written s t q b n ∧ Exact t q b n ∧
      ∀ f : JournalOpenRule.Fixed, JournalOpenRights.Reserve rt
        {f with dom := b.domain,market := b.market,insurance := (result b n).ins}
        b.vault.raw.account.key b.mint.raw.account.key b.auth.raw.account.key := by
  obtain ⟨b,rfl,yes,write⟩ := applied h ok
  exact ⟨b,rfl,yes,by rw [TopUpInsuranceAttempt.calledRows,ite_eq_left yes.1],
    attempted.mpr ⟨yes,rfl,rfl⟩,write,TopUpInsuranceFunds.balances yes write,TopUpInsuranceFunds.bound yes⟩

end Program.TopUpInsuranceRights
