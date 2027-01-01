import DefaultRecoveryBinding

namespace Program.DefaultRecoveryRights
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultRecoveryRule
open DefaultRecoveryWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultRecoveryWire (ptrs)
open AdlPermitFields (Data Width)
open CollectSequence (bind)
variable {slot : UInt64} {d : Ptr}
open DefaultRecoveryPlan (admitCase)
open DefaultRecoveryBank (Bank)
open DefaultRecoveryPublish (Written)
open AdlPermitExposure (equity)
open BankWire (message)
variable {all : List Row}

/-- All positions, funds, claims, reserves, tick rights, orders, historical
evidence and guardian authority are read-only during this phase transition. -/
def protectedRows (b : Bundle) (rest : List Row) :=
  b.g::b.d::b.m::b.st::b.role::b.e::b.ma::b.ip::b.l::b.r::rest

structure Issued (rt : Runtime) (slot : UInt64)
    (b : Bundle) (rest : List Row) (after : Bundle) : Prop where
  guardian : b.g.raw.signer = true ∧ AdlPermitRule.guardian rt (common b) ∧
    rt.now < RiskWire.signed b.role.raw.data 79 8
  pending : byte b.risk.raw 213 = 1
  incident : word b.e.raw 46 = word b.risk.raw 222 ∧ word b.e.raw 54 = word b.risk.raw 214
  generation : word b.ip.raw 129 = word b.e.raw 94
  historicalDeficit : 0 < RiskWire.signed b.e.raw.data 182 16
  observation : TradeDecision.Valid b.st.raw b.risk.raw slot.toNat rt.now
  membership : DefaultPendingWitnessed.prior rt b.ip.raw b.l.raw b.r.raw rest = true
  currentDeficit : 0 < (-equity b.ip.raw b.risk.raw).toNat ∧ (-equity b.ip.raw b.risk.raw).toNat < 2^127
  recovery : DefaultRecoveryBinding.Entered after.risk.raw b.risk.raw
  unchanged : protectedRows after rest = protectedRows b rest
  balances : (rows after rest).map (·.funds) = (rows b rest).map (·.funds)
  riskFrame : after.risk.raw.account = b.risk.raw.account ∧ after.risk.raw.data.length = b.risk.raw.data.length

theorem issued (h : admitCase rt slot msg b rest) :
    Issued rt slot b rest (output b) := by
  obtain ⟨⟨_,guardian,⟨risk,e⟩,_⟩,⟨auth,gen,prior⟩,_,⟨live,leg,cash,_,member,neg⟩,checked⟩ :=
    h.2.2.2
  have valid : TradeDecision.Valid b.st.raw b.risk.raw slot.toNat rt.now := by
    simp only [TradeDecision.outcome,Option.or_eq_none_iff,TradeDecision.price,
      TradePolicy.profile,TradePolicy.current,TradeDecision.Valid,TradeDecision.pass,
      and_true,and_assoc,RouteRule.Recent] at live ⊢
    exact live
  have limit := (AdlPermitNet.range leg valid.2.2.2.2.2.2.2.2.2 cash).1
  exact ⟨⟨h.2.2.1.1.1,guardian,auth⟩,risk.2.2.2.2.2,e.2.2.2.2,gen,prior,
    valid,member,⟨by omega,by omega⟩,DefaultRecoveryBinding.entered _
      (DefaultRecoveryHeader.width h.2.2.1).risk checked,rfl,rfl,⟨rfl,(DefaultRecoveryPlan.size h).2⟩⟩

/-- No guardian can enter recovery again while the updated risk row stands. -/
theorem once {after next : Bundle} (issue : Issued rt slot b rest after)
    (same : next.risk = after.risk) (rt' : Runtime) (slot' : UInt64) (msg' : Bytes) (tail : List Row) :
    attempt rt' slot' msg' (rows next tail) = none := by
  cases eq : attempt rt' slot' msg' (rows next tail) with
  | none => rfl
  | some out =>
    obtain ⟨out,ev⟩ := out
    obtain ⟨req,_⟩ := DefaultRecoveryPlan.attempted.mp eq
    have fresh := (issued req).pending
    rw [same,issue.recovery.status] at fresh
    contradiction

theorem receipt (h : Bank s p len xs rt all) (ok : DefaultRecovery.entry p s = .ok () t) :
    ∃ b rest, all = rows b rest ∧
      attempt rt s.slot (message s p xs len) all = some (rows (output b) rest,event b) ∧
      admitCase rt s.slot (message s p xs len) b rest ∧
      Written s t (slots p xs len) b ∧ Issued rt s.slot b rest (output b) := by
  obtain ⟨b,rest,rfl,good,write⟩ := DefaultRecoverySigned.applied h ok
  exact ⟨b,rest,rfl,DefaultRecoveryPlan.attempted.mpr ⟨good,rfl,rfl⟩,good,write,issued good⟩

end Program.DefaultRecoveryRights
