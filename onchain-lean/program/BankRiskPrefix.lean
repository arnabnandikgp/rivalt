import BankSetupStop

namespace Program.BankRiskPrefix
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open CreateBank CreateSingle BankCreateAttempt BankCreateStop ObserveRisk ObserveRiskRoute
variable {xs : List SerializedAccSpec} {e : Env} {o protocol d st sys : Raw}
    {z : Slots} {limit : UInt16} {post : SvmState}
    (link : ObserveRiskEntry.Linked s p xs z e o protocol d m st a sys limit)

include link

theorem authorized (ok : auth z s = .ok () t) : ObserveSetup.entry p s = issue z limit t := by
  have frame := (ObserveAccess.authorized link.admin 6004).frame _ ok
  have kept := OwnerScratch.keepInput link.bytes link.above (GovernInput.below frame)
  have size : (ix limit).length = 10 := by simp [ix,tag,width]
  have arg := OwnerRead.read16 kept 8 (by omega)
  have eq : ((ix limit).drop 8).take 2 = encode 2 limit.toNat := rfl
  rw [Wire.read,eq,roundTrip _ _ limit.toNat_lt] at arg
  have word : t.readU16 (z.msg+8) = limit := by
    rw [← link.eq]
    exact UInt16.toNat_inj.mp arg
  rw [route link.serialized link.wide link.count limit link.bytes,link.eq,execute]
  simp only [Bind.bind,SolanaM.bind,ok,loadU16,rawLoadU16,word]

theorem openedCall (ok : auth z s = .ok () t) {b : UInt8} (op : opened t u z b) :
    ObserveSetup.entry p s = finish z limit b u ∧
    Allocated u z.g z.dst z.pid 243 o.account.key e.runtime.clearing (funds s z.g) (cost s 243) := by
  have effect := (allocation (link.mapping t ok) op).2
  unfold cost at effect
  rw [ObserveRiskEntry.payer link ok,link.schedule t ok] at effect
  obtain ⟨fresh,w,found,call⟩ := op
  refine ⟨?_,effect⟩
  rw [authorized link ok,parts]
  simp only [Bind.bind,SolanaM.bind,fresh,setupStep,found,Pure.pure,SolanaM.pure,call]

theorem permitted (ok : auth z s = .ok () t) :
    (∃ b w, opened t w z b) ↔
    Addressed e o a sys (seeds d m) ∧ cost s 243 ≤ funds s z.g := by
  have eq := BankCreateReturn.accepted (link.mapping t ok)
  unfold cost at eq
  rw [ObserveRiskEntry.payer link ok,link.schedule t ok] at eq
  exact eq

end Program.BankRiskPrefix
