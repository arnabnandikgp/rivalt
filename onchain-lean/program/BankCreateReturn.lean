import BankCreateAttempt

namespace Program.BankCreateReturn
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open CreateSingle CreateBank CreateInvoke
variable {args : SvmState} {g d sys pid buf count space : Ptr}
    {e : Env} {o dst system : Raw} {seeds : List Bytes}
    (h : Mapping s args g d sys pid buf count space e o dst system seeds)
open BankCreateAttempt

def Reverted (ix buf : Ptr) (w : SvmState) (code : Ptr) (post : SvmState) :=
  sysInvokeSignedC ix (ix+72) 2 (buf+96) 1 w = .err code post ∨
    (sysInvokeSignedC ix (ix+72) 2 (buf+96) 1 w = .ok code post ∧ code ≠ 0)

theorem failed {b : UInt8} {w : SvmState} {ix fee : Ptr}
    (a : Attempt s args g d sys pid buf count space b t w ix fee)
    (short : funds s g < cost s space) :
    ∃ code post, Reverted ix buf w code post ∧
      Create.invoke g d sys pid space buf t = .err code post := by
  have bad : ¬ ∃ post, sysInvokeSignedC ix (ix+72) 2 (buf+96) 1 w = .ok 0 post :=
    fun ok => Nat.not_le_of_lt short (a.price ▸ a.result.mp ok)
  obtain ⟨z,rent,build⟩ := a.prepared
  rw [CreateInvoke.parts]
  simp only [Bind.bind,SolanaM.bind,rent,build]
  cases call : sysInvokeSignedC ix (ix+72) 2 (buf+96) 1 w with
  | err code post => exact ⟨code,post,.inl call,rfl⟩
  | ok rc post =>
    have nz : rc ≠ 0 := fun eq => bad ⟨post,eq ▸ call⟩
    refine ⟨rc,post,.inr ⟨call,nz⟩,?_⟩
    simp [readback,Bind.bind,SolanaM.bind,SolanaM.require,SolanaM.fail,nz]

include h in
theorem accepted : (∃ b w, Opened s args w g d sys pid buf count space b) ↔
    Addressed e o dst system seeds ∧ cost s space ≤ funds s g := by
  constructor
  · rintro ⟨b,w,step⟩
    obtain ⟨⟨ready,addr,cash⟩,_⟩ := allocation h step
    exact ⟨⟨ready,b,addr⟩,cash⟩
  · rintro ⟨⟨ready,b,addr⟩,cash⟩
    exact ⟨b,(admissible h).mpr ⟨ready,addr,cash⟩⟩

end Program.BankCreateReturn
