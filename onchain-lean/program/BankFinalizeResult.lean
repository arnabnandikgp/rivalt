import BankFinalize

namespace Program.BankFinalizeResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundFinalAdmission FundFinalRoute
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {out : FundingWire.Final} {r : Raw}
open BankFinalize

def changed (i : Nat) := i = 2 ∨ i = 3 ∨ i = 4

structure Result (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (out : FundingWire.Final) (width : Ptr := 16) : Prop where
  preserved : BankRetain.Preserved s t p xs width changed
  risk : (row t p xs 2).data = out.risk.data
  funding : (row t p xs 3).data = out.fund.data
  accumulator : (row t p xs 4).data = out.accumulator.data
  event : traceOf t = traceOf (OwnerTriple.logged s [out.event])

section
variable {width : Ptr} (h : BankFinalize.Input s p xs e width)
include h

theorem result (effects : FundFinalInput.Effect s t (slots p xs width) out) : Result s t p xs out width := by
  have post := effects.images
  refine ⟨BankRetain.preserve h.table ?_,
    BankActivePost.atRow post.risk (post.riskSize.trans h.risk.width.symm),
    BankActivePost.atRow post.fund (post.fundSize.trans h.funding.width.symm),
    BankActivePost.atRow post.acc (post.accSize.trans h.accumulator.width.symm),effects.trace⟩
  intro k hi outside
  have risk := outside 2 h.risk.index (.inl rfl)
  have fund := outside 3 h.funding.index (.inr (.inl rfl))
  have acc := outside 4 h.accumulator.index (.inr (.inr rfl))
  rw [h.risk.width] at risk
  rw [h.funding.width] at fund
  rw [h.accumulator.width] at acc
  exact effects.keep k hi risk fund acc

end

variable (h : BankFinalize.Input s p xs e)
include h

variable (cfg : FundConfig.Valid (row s p xs 3))
include cfg

theorem decision : (∃ t, Fund.entry p s = .ok () t) ↔
    ∃ out, FundFinalWire.Host e (message s p xs 16) (rows s p xs) out :=
  FundFinalEntry.accepted (linked h cfg)

theorem committed (ok : Fund.entry p s = .ok () t) :
    ∃ out, FundFinalWire.Host e (message s p xs 16) (rows s p xs) out ∧ Result s t p xs out := by
  obtain ⟨out,host,effect⟩ := FundFinalEntry.committed (linked h cfg) ok
  exact ⟨out,host,result h effect⟩

end Program.BankFinalizeResult
