import BankRiskRefusal

namespace Program.BankFundingPrefix
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open CreateBank CreateSingle BankCreateAttempt BankCreateStop ObserveFundBank ObserveFundRoute
variable {xs : List SerializedAccSpec} {e : Env} {o protocol d st sys : Raw}
    {z : Slots} {n : Ptr} {ix : Bytes} {post : SvmState}
    (link : ObserveFundEntry.Linked s p xs z n e o protocol d m st a f x sys ix)

def Charge (s : SvmState) (z : Slots) (e : Env) (o m dst sys : Raw) (acc : Bool) :=
  Addressed e o dst sys (ObserveFundRecord.seeds m acc) ∧
    (if acc then costBoth s else cost s 283) ≤ funds s z.g

theorem openRecord {acc : Bool} {dst : Raw} {q : Ptr}
    (ctx : ObserveFundRecord.Context t z.g z.m q z.sys z.pid e o m dst sys acc) :
    (∃ w, Observe.createFund z.g z.m q z.sys z.pid acc t = .ok () w) ↔
    Addressed e o dst sys (ObserveFundRecord.seeds m acc) ∧
      cost t (ObserveFundRecord.space acc) ≤ funds t z.g := by
  constructor
  · rintro ⟨w,ok⟩
    obtain ⟨b,created⟩ := ObserveFundRecord.created ctx ok
    obtain ⟨ready,key,le⟩ := created.allowed
    exact ⟨⟨ready,b,key⟩,le⟩
  · rintro ⟨⟨ready,b,key⟩,le⟩
    obtain ⟨w,step,_⟩ := ObserveFundRecord.funded (b := b) ctx ⟨ready,key,le⟩
    exact ⟨w,step⟩

include link
variable (ok : auth z s = .ok () t)
include ok

theorem first : (∃ w, fund z t = .ok () w) ↔ Charge s z e o m f sys false := by
  have rule := openRecord (link.bank t ok).first
  unfold cost at rule
  rw [link.schedule t ok,ObserveFundEntry.payer link ok] at rule
  exact rule

theorem second (one : fund z t = .ok () u) :
    (∃ w, accumulator z u = .ok () w) ↔ Charge s z e o m x sys true := by
  have ctx := link.bank t ok
  obtain ⟨_,left⟩ := ObserveFundRecord.created ctx.first one
  have rule := openRecord (ctx.second u one)
  have le : cost t 283 ≤ funds t z.g := left.allowed.2.2
  have debit : funds u z.g = funds t z.g - cost t 283 := left.debit
  change (∃ w, accumulator z u = .ok () w) ↔
    Addressed e o x sys (ObserveFundRecord.seeds m true) ∧ cost u 150 ≤ funds u z.g at rule
  unfold cost at rule le debit
  rw [debit,left.rent,link.schedule t ok,ObserveFundEntry.payer link ok] at rule
  rw [link.schedule t ok,ObserveFundEntry.payer link ok] at le
  rw [rule]
  unfold Charge costBoth cost
  apply and_congr_right
  intro _
  rw [ite_eq_left rfl]
  omega

end Program.BankFundingPrefix
