import LaneCashProvisional

namespace Program.LaneCashClaimTerms
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (asBytes field)
open EventBuffer FundBuffer
open LaneEndEventWord (putWord putByte)
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
variable {s t u : SvmState} {ctx p r m b key prior rev : Ptr}
    {ma pos record : Raw} {xs ys : Bytes} {cap n : Nat} {a : Accounts} {plan : Plan}

open LaneCashClaimBody (rates values amounts)
open LaneCashWire (money market)
open LaneCashPlan (out)
open LaneCashEvents (revision first changed)
open LaneEndWire (set)
open LaneEndField (same len)
open Portfolio (Row valid due settled)
open WideDivide (pack)
open WideMemory (value)
variable {x : Row} {y : LaneCashMove.Funds} {ks : List Key} {pair : Option LaneCashPlan.AccountsPaid}

open LaneCashProvisional (Shape root slot ms ps)
open LaneCashPacked (Packed)
open CollectSequence (bind refused)
variable {seq : Ptr} {e : Governance.Env} {rows : List Raw} {req : LaneCashWire.Request}

structure Terms (a : Accounts) (plan : Plan) : Prop where
  shape : Shape a
  basis : plan.position.basis = (Venue.Release.leg a.position).basis
  cash : plan.after.cash < 2^64
  free : plan.after.free < 2^64
  fraction : plan.after.fraction < 2^64

theorem fromPlan (h : Shape a) (ok : LaneCashPlan.plan e a rows req = some plan) : Terms a plan := by
  obtain ⟨_,basis,_,_,_,funded,free⟩ := LaneCashEffects.invariant ok
  obtain ⟨cash,frac,_⟩ := (LaneCashHealth.funded_iff ..).mp funded
  unfold LaneEndCredit.limit at free cash
  unfold LaneEndCredit.unit at frac
  exact ⟨h,basis,by omega,by omega,by omega⟩

theorem keyAt (h : Shape a) (i : Nat) (endAt : i+32 ≤ 83) (plan : Plan) :
    field (root a plan) i 32 = asBytes (CashWire.key a.margin i) := by
  rw [← LaneEndBudgetFields.keyField (by rw [h.margin];omega)]
  have fit : 83+8 ≤ a.margin.data.length := by rw [h.margin];decide
  exact LaneEndBudgetFields.sliceEq (by rw [ms h];omega) (by rw [h.margin];omega)
    (same fit (.inl endAt))

theorem payload (h : Terms a plan) (get : seq.toNat = read a.execution.data 108 8)
    (ok : revision a < 2^64) (post : LaneCashClaim.Posted plan rev) :
    LaneCashClaim.payload a.position.account.key (root a plan) (slot a plan) plan seq rev =
      LaneCashEvents.claim a plan := by
  have sz := h.shape
  have fields := LaneCashProvisional.fieldAt sz plan
  apply LaneCashClaim.host
  · rw [keyAt sz 10 (by decide),sz.domain]
  · rw [keyAt sz 42 (by decide),sz.owner]
  · rw [fields 53 4 (by decide) (by decide),sz.market]
  · rw [UInt64.toNat_add,get]
    exact Nat.mod_eq_of_lt ok
  · exact fields 129 8 (by decide) (by decide)
  · exact fields 57 8 (by decide) (by decide)
  · rw [fields 65 16 (by decide) (by decide),h.basis]
    exact CollectLogFields.signed _ 65 16 (by rw [sz.position];decide)
  · exact LaneCashProvisional.cash sz h.cash
  · exact post

theorem room (get : seq.toNat = read a.execution.data 108 8) :
    seq ≠ 0xffffffffffffffff ↔ revision a < 2^64 := by
  rw [revision,← get,ne_eq,← UInt64.toNat_inj,show (0xffffffffffffffff:Ptr).toNat = 2^64-1 by decide]
  have := seq.toNat_lt
  omega

end Program.LaneCashClaimTerms
