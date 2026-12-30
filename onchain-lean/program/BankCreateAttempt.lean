import BankSetupHost

namespace Program.BankCreateAttempt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open CreateSingle CreateBank CreateInvoke
variable {args : SvmState} {g d sys pid buf count space : Ptr}
    {e : Env} {o dst system : Raw} {seeds : List Bytes}
    (h : Mapping s args g d sys pid buf count space e o dst system seeds)

def Addressed (e : Env) (o dst system : Raw) (seeds : List Bytes) :=
  CreateFresh.Ready o dst system 0 ∧ ∃ b, e.derive seeds = some (dst.account.key,b)

/- Reaching the call is different from its return status. The bank
contract links rc = 0 to the available balance only for the prepared call. -/
structure Attempt (s args : SvmState) (g d sys pid buf count space : Ptr)
    (b : UInt8) (t w : SvmState) (ix fee : Ptr) : Prop where
  ready : Create.fresh g d sys s = .ok () s
  found : Create.find d pid buf count args = .ok b t
  prepared : Prepared t w g d sys pid space ix fee
  price : fee.toNat = cost s space
  result : (∃ post, sysInvokeSignedC ix (ix+72) 2 (buf+96) 1 w = .ok 0 post) ↔
    fee.toNat ≤ funds s g

def Reached (s args : SvmState) (g d sys pid buf count space : Ptr) :=
  ∃ b t w ix fee, Attempt s args g d sys pid buf count space b t w ix fee

include h in
theorem reaches : Reached s args g d sys pid buf count space ↔ Addressed e o dst system seeds := by
  constructor
  · rintro ⟨b,t,_,_,_,a⟩
    obtain ⟨key,_⟩ := (CreateFind.returned h.room h.small h.image b t).mp a.found
    exact ⟨((CreateFresh.fresh h.input).mp a.ready).1,b,h.derives.trans key⟩
  · rintro ⟨ready,b,key⟩
    have lookup := h.derives.symm.trans key
    have witness : ∃ u, search args buf count pid = .ok 0 u := by
      cases eq : search args buf count pid with
      | err => rw [eq] at lookup; contradiction
      | ok rc u =>
        rw [eq,CreateFind.result] at lookup
        split at lookup
        · next zero => exact ⟨u,by rw [zero]⟩
        · contradiction
    obtain ⟨u,call⟩ := witness
    have bank := h.bank ready b key u call
    have fits := bank.address.bytes.fits
    rw [width] at fits
    obtain ⟨w,ix,fee,valid,_,costEq⟩ :=
      prepare bank.layout bank.supported bank.room bank.address.above fits g d sys
    rw [h.schedule u call] at costEq
    exact ⟨b,_,w,ix,fee,(CreateFresh.fresh h.input).mpr ⟨ready,rfl⟩,
      (CreateFind.returned h.room h.small h.image b _).mpr ⟨lookup,u,call,rfl⟩,
      valid,costEq,bank.payable w ix fee valid⟩

end Program.BankCreateAttempt
