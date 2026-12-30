import LaneCashMovementFields

namespace Program.LaneCashMovement
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan)
open LaneCashSettled (free)
open LaneCashEvents (marginRevision transfer)
open AccountView (keyPtr)
open LaneCashMovementFields (Input)
open CashEntry (Movement)
variable {s t : SvmState} {ip : Ptr} {a : Accounts} {plan : Plan} {req : Request}
    {slot amount : Ptr} {ma pos : Ptr}

def event (a : Accounts) (req : Request) (plan : Plan) (slot : Ptr) : Movement :=
  ⟨7,a.domain.account.key,slot,UInt64.ofNat (marginRevision a),2,a.owner.account.key,
    if req.into then a.margin.account.key else a.position.account.key,
    if req.into then a.position.account.key else a.margin.account.key,UInt64.ofNat req.amount,
    UInt64.ofNat (if req.into then plan.after.free else plan.after.cash),
    UInt64.ofNat (if req.into then plan.after.cash else plan.after.free)⟩

def run (ma pos amount : Ptr) (into : Bool) : SolanaM Unit :=
  if into then Owner.emit ma ma pos amount 2 else Owner.emit ma pos ma amount 2

theorem send (h : Input s ma pos a plan) (value : req.amount = amount.toNat) :
    ∃ t, run ma pos amount req.into s = .ok () t ∧
      OwnerEmit.Emits s t (event a req plan s.slot) ∧ t.stackSp = s.stackSp-240 := by
  have domain := LaneCashMovementFields.name h 10 (by decide)
  have owner := LaneCashMovementFields.name h 42 (by decide)
  rw [h.terms.shape.domain] at domain
  rw [h.terms.shape.owner] at owner
  have addr : Address.Stored s (keyPtr ma) a.margin.account.key := ⟨h.actor.above,h.actor.image⟩
  have ip : Address.Stored s (keyPtr pos) a.position.account.key := ⟨h.target.above,h.target.image⟩
  obtain ⟨seq,free,cash⟩ := LaneCashMovementFields.values h
  have amt : (event a req plan s.slot).amount = amount := by
    change UInt64.ofNat req.amount = _
    rw [value,UInt64.ofNat_toNat]
  cases dir : req.into with
  | true =>
    have ready : OwnerEmit.Inputs s ma ma pos 2 (event a req plan s.slot) := by
      simp only [event,dir,ite_true]
      exact ⟨h.layout,rfl,rfl,rfl,domain,owner,addr,ip,seq,free,cash⟩
    obtain ⟨t,op,emit⟩ := OwnerEmit.emitted ready
    rw [amt] at op
    exact ⟨t,op,emit,LaneStartMovement.movement op⟩
  | false =>
    have ready : OwnerEmit.Inputs s ma pos ma 2 (event a req plan s.slot) := by
      simp only [event,dir,Bool.false_eq_true,ite_false]
      exact ⟨h.layout,rfl,rfl,rfl,domain,owner,ip,addr,seq,cash,free⟩
    obtain ⟨t,op,emit⟩ := OwnerEmit.emitted ready
    rw [amt] at op
    exact ⟨t,op,emit,LaneEndLevel.movement op⟩

theorem payload (a : Accounts) (req : Request) (plan : Plan) (slot : Ptr) :
    movement (event a req plan slot) = transfer a req plan slot.toNat := by
  rw [transfer,UInt64.ofNat_toNat]
  rfl

end Program.LaneCashMovement
