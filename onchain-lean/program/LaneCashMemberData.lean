import LaneCashMemberWords

namespace Program.LaneCashMemberData
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request policy)
open LaneCashPlan (Plan destination)
open LaneCashOutcome (position)
open LaneCashProvisional (Shape)
open Governance (Env)
open LaneCashPrior (orders)
open TickMemberFunds (allowed)
open TickMemberWeight (member)
open WideMemory (value)
open WideDivide (pack)
open LaneCashFields (fixedPart eligible)
open LaneCashMemberWords (qty)
variable {s : SvmState} {ip : Ptr} {a : Accounts} {rows : List Raw} {req : Request} {e : Env}
    {plan : Plan}

structure Readings (s : SvmState) (ip : Ptr) (a : Accounts) (plan : Plan) : Prop where
  cash : (s.readU64 (ip+45)).toNat = plan.after.cash
  qty : TickIndex.lots (s.readU64 (ip+57)) = plan.position.q
  basis : value s (ip+65) = pack plan.position.basis
  reserved : (s.readU64 (ip+137)).toNat = (policy a).reservedCash
  pending : (s.readU32 (ip+145) != 0) = orders a
  fraction : (s.readU64 (ip+149)).toNat = plan.after.fraction

theorem reads (h : Shape a) (im : BytesAt s ip (position a plan).data)
    (ok : LaneCashPlan.plan e a rows req = some plan) :
    Readings s ip a plan := by
  have sz := LaneCashCopy.size h plan
  have terms := LaneCashClaimTerms.fromPlan h ok
  obtain ⟨cash,frac⟩ := LaneCashFields.funds terms
  obtain ⟨qty,num,basis⟩ := qty _ sz im
  rw [fixedPart h _ 145 4 (by decide) (by decide) (by decide)] at num
  refine ⟨(read64 im 45 (by omega)).trans cash,?_,?_,
    (read64 im 137 (by omega)).trans (fixedPart h _ 137 8 (by decide) (by decide) (by decide)),
    num,(read64 im 149 (by omega)).trans frac⟩
  · rw [qty,(LaneCashEffects.invariant ok).1]
    change RiskWire.signed _ 57 8 = RiskWire.signed _ 57 8
    rw [RiskWire.signed,RiskWire.signed,fixedPart h _ 57 8 (by decide) (by decide) (by decide)]
  · rw [basis,terms.basis]
    change pack (RiskWire.signed _ 65 16) = pack (RiskWire.signed _ 65 16)
    rw [RiskWire.signed,RiskWire.signed,fixedPart h _ 65 16 (by decide) (by decide) (by decide)]

theorem held (h : Readings s ip a plan) :
    LaneCashDepositLimit.reservation s ip = ((policy a).reservedCash == 0 || orders a) := by
  rw [LaneCashDepositLimit.reservation,h.pending]
  have eq : (s.readU64 (ip+137) == 0) = ((policy a).reservedCash == 0) := by
    apply Bool.eq_iff_iff.mpr
    rw [beq_iff_eq,beq_iff_eq,← UInt64.toNat_inj,UInt64.toNat_zero,h.reserved]
  rw [eq]

theorem allowedHere (h : Readings s ip a plan) (ok : LaneCashPlan.plan e a rows req = some plan) :
    allowed (s.readU64 (ip+45)) (s.readU64 (ip+149)) :=
  eligible h.cash h.fraction ok

theorem destinationHere (h : Readings s ip a plan) :
    member plan.position (s.readU64 (ip+45)) (s.readU64 (ip+149)) = destination plan := by
  rw [member,h.cash,h.fraction];rfl

end Program.LaneCashMemberData
