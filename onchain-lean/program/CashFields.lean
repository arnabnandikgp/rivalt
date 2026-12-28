import CashEmit
import OwnerPay

namespace Program.CashFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts CashEntry OwnerImage OwnerEvents FundSpec CashPlan ObserveWrite CashStore OwnerEmit

/-! Read the post-transfer wallet and margin from the addresses used
by Cash.movement. The source is the margin only for a withdrawal. -/
structure Fields (s : SvmState) (ma wa : Ptr) (c : Context) (b : Balances) : Prop where
  layout : EventBuffer.Layout s
  distinct : ma ≠ wa
  domain : Address.Stored s (AccountView.dataPtr ma+10) c.domain.key
  owner : Address.Stored s (AccountView.dataPtr ma+42) c.owner
  margin : Address.Stored s (AccountView.keyPtr ma) c.margin.key
  wallet : Address.Stored s (AccountView.keyPtr wa) c.wallet.account.key
  revision : Field s (AccountView.dataPtr ma+101) b.marginSeq
  cash : Field s (AccountView.dataPtr ma+83) b.funds.cash
  token : Field s (AccountView.dataPtr wa+64) b.wallet

def movement (ma wa n : Ptr) (w : Bool) :=
  if w then Cash.movement ma ma wa n 1 else Cash.movement ma wa ma n 0

variable {s : SvmState} {ma wa : Ptr} {c : Context} {b : Balances}

theorem run (h : Fields s ma wa c b) (n : Ptr) (w : Bool) :
    ∃ t, movement ma wa n w s = .ok () t ∧ Emits s t (event c s.slot n w b) := by
  have m : CashEmit.cashAt ma ma = AccountView.dataPtr ma+83 := by simp [CashEmit.cashAt]
  have wallet : CashEmit.cashAt ma wa = AccountView.dataPtr wa+64 := by
    simp [CashEmit.cashAt,h.distinct]
  cases w
  · have fields : CashEmit.Inputs s ma wa ma 0 (event c s.slot n false b) :=
      ⟨⟨h.layout,rfl,rfl,rfl,h.domain,h.owner,h.wallet,h.margin,h.revision⟩,
        by rw [wallet];exact h.token,by rw [m];exact h.cash⟩
    have done := CashEmit.emitted fields
    exact done
  · have fields : CashEmit.Inputs s ma ma wa 1 (event c s.slot n true b) :=
      ⟨⟨h.layout,rfl,rfl,rfl,h.domain,h.owner,h.margin,h.wallet,h.revision⟩,
        by rw [m];exact h.cash,by rw [wallet];exact h.token⟩
    have done := CashEmit.emitted fields
    exact done

end Program.CashFields
