import OrderWrites

namespace Program.OrderQuiet
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents

theorem start (x y pid : Ptr) : BankTrace.Silent (OrderClose.header x y pid) := by
  unfold OrderClose.header
  apply BankTrace.bind (BankTrace.signature _ _)
  intro
  apply BankTrace.bind (BankTrace.writable _ _)
  intro
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (BankTrace.writable _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => BankTrace.require _ _

theorem control (x y n h : Ptr) : BankTrace.Silent (OrderClose.authorized x y n h) := by
  unfold OrderClose.authorized
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  dsimp only
  split
  · apply BankTrace.bind
    · intro s
      obtain ⟨_,ok⟩ := OrderAuthority.next s y
      rw [ok];rfl
    intro cursor
    apply BankTrace.bind (BankTrace.require _ _)
    intro
    apply BankTrace.bind
    · intro s
      obtain ⟨_,ok,_⟩ := OrderAuthority.tail s cursor (n-2).toUInt8.toUInt64
      rw [ok];rfl
    exact fun _ _ => rfl
  · apply BankTrace.bind (BankTrace.require _ _)
    intro
    apply BankTrace.bind (fun _ => rfl)
    exact fun _ => BankTrace.require _ _

end Program.OrderQuiet
