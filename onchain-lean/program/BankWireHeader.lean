import BankRetireReuse
import OwnerWire

namespace Program.BankWireHeader
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTrace OwnerEntry
variable {a d pid : Ptr}

theorem passes : OwnerWire.header a d pid s = .ok () t ↔ Authorized s a d pid ∧ t = s := by
  simp [OwnerWire.header,Authorized,Owner.check,AccountView.dataLen,bind_ok_iff,OwnerContext.one,
    requireNonDup_ok_iff,requireWritable_ok_iff,requireKeyEq_ok_iff,require_ok_iff,and_assoc]

theorem agrees (valid : Authorized s a d pid) :
    OwnerWire.authorize a d pid s = Owner.requireMargin a d pid 6005 s := by
  have head := (headerCheck _ _ _ _ _).mpr ⟨valid,rfl⟩
  have now := passes.mpr ⟨valid,rfl⟩
  rw [marginParts]
  simp only [OwnerWire.authorize,Bind.bind,SolanaM.bind,head,now]

theorem accepts :
    OwnerWire.authorize a d pid s = .ok () t ↔ Owner.requireMargin a d pid 6005 s = .ok () t := by
  rw [marginParts]
  simp [OwnerWire.authorize,bind_ok_iff,OwnerContext.one,passes,headerCheck]

theorem header (owner acc pid : Ptr) : Silent (OwnerWire.header owner acc pid) := by
  unfold OwnerWire.header
  apply BankTrace.bind (original _ _)
  intro
  apply BankTrace.bind (BankTrace.writable _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (require _ _)
  exact fun _ => BankTrace.key _ _ _

theorem silent (owner ma id : Ptr) : Silent (OwnerWire.authorize owner ma id) := by
  unfold OwnerWire.authorize
  apply BankTrace.bind (header _ _ _)
  intro
  apply BankTrace.bind (BankChecks.address _ _ _)
  exact fun _ => BankChecks.live _ _

theorem pair (owner ma id msg width : Ptr) : Silent (OwnerWire.pair owner ma id msg width) := by
  unfold OwnerWire.pair
  apply BankTrace.bind (original _ _)
  intro
  apply BankTrace.bind (signature _ _)
  intro
  apply BankTrace.bind (silent _ _ _)
  intro
  apply BankTrace.bind (require _ _)
  exact fun _ => BankAttempt.select _ _ _

end Program.BankWireHeader
