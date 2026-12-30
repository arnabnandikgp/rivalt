import CreateInvoke

namespace Program.CreateBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage AccountImage CreateInvoke

/-! Contract of one classic System create on the supported bank. The
runtime relation is an assumption about the syscall on each prepared
buffer. Neither instruction admission nor the governance key is assumed. -/

abbrev cost (s : SvmState) (n : Ptr) := Rent.minimum (CreateRent.schedule s.rent) n.toNat
abbrev funds (s : SvmState) (p : Ptr) := (s.readU64 (p+ABI.accLamportsOffset)).toNat

structure Allocated (t : SvmState) (g d pid space : Ptr) (payer program : Key)
    (cash fee : Nat) : Prop where
  signer : Address.Stored t (AccountView.keyPtr g) payer
  owner : Address.Stored t (AccountView.ownerPtr d) program
  id : Address.Stored t pid program
  length : t.readU64 (d+ABI.accDataLenOffset) = space
  zero : BytesAt t (AccountView.dataPtr d) (Creation.zeros space.toNat)
  debit : funds t g = cash - fee
  credit : funds t d = fee

structure Bank (s : SvmState) (g d sys pid space seeds : Ptr) (payer program : Key) (cash : Nat) : Prop where
  layout : CreateRent.Layout s
  supported : CreateRent.Supported s.rent space
  room : 264 ≤ s.stackSp.toNat
  address : Address.Stored s pid program
  payable : ∀ w buf amount, Prepared s w g d sys pid space buf amount →
    ((∃ t, sysInvokeSignedC buf (buf+72) 2 (seeds+96) 1 w = .ok 0 t) ↔ amount.toNat ≤ cash)
  effects : ∀ w buf amount t, Prepared s w g d sys pid space buf amount →
    sysInvokeSignedC buf (buf+72) 2 (seeds+96) 1 w = .ok 0 t →
    Allocated t g d pid space payer program cash amount.toNat

theorem created {s t : SvmState} {g d sys pid space seeds : Ptr}
    {payer program : Key} {cash : Nat} (bank : Bank s g d sys pid space seeds payer program cash)
    (ok : Create.invoke g d sys pid space seeds s = .ok () t) :
    cost s space ≤ cash ∧ Allocated t g d pid space payer program cash (cost s space) := by
  obtain ⟨⟨amount,call⟩,_⟩ := (issued ..).mp ok
  have price := (debit bank.layout call).2.2.1
  obtain ⟨w,buf,ready,step⟩ := call
  unfold cost
  rw [← price]
  exact ⟨(bank.payable w buf amount ready).mp ⟨t,step⟩,bank.effects w buf amount t ready step⟩

theorem funded {s : SvmState} {g d sys pid space seeds : Ptr}
    {payer program : Key} {cash : Nat} (bank : Bank s g d sys pid space seeds payer program cash) :
    (∃ t, Create.invoke g d sys pid space seeds s = .ok () t) ↔ cost s space ≤ cash := by
  constructor
  · rintro ⟨t,ok⟩
    exact (created bank ok).1
  · intro enough
    have fits := bank.address.bytes.fits
    rw [width] at fits
    obtain ⟨w,buf,amount,ready,_,price⟩ :=
      prepare bank.layout bank.supported bank.room bank.address.above fits g d sys
    obtain ⟨t,step⟩ := (bank.payable w buf amount ready).mpr (by rw [price];exact enough)
    have a := bank.effects w buf amount t ready step
    have own : KeyAt t (AccountView.ownerPtr d) program := a.owner.bytes.data
    have id : KeyAt t pid program := a.id.bytes.data
    exact ⟨t,(issued ..).mpr ⟨⟨amount,w,buf,ready,step⟩,a.length,(keyEq own id).mpr rfl⟩⟩

end Program.CreateBank
