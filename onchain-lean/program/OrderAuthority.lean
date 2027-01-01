import OrderHeader

namespace Program.OrderAuthority
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Env Row Active Authorized)
open AccountView (dataPtr keyPtr)
open CollectSequence (bind)
variable {s t : SvmState} {x y n : Ptr} {a b : Row} {e : Env}

theorem next (s : SvmState) (y : Ptr) : ∃ z, AccountView.nextCursor y s = .ok z s := by
  simp only [AccountView.nextCursor,Bind.bind,SolanaM.bind,rawLoadU8]
  split <;> exact ⟨_,rfl⟩

theorem tail (s : SvmState) (x n : Ptr) :
    ∃ code, OrderClose.tailCode x n s = .ok code s ∧ (code = 6028 ∨ code = 2040) := by
  induction x,n using OrderClose.tailCode.induct with
  | case1 x => rw [OrderClose.tailCode,dite_eq_left rfl];exact ⟨6028,rfl,Or.inl rfl⟩
  | case2 x n ne ih =>
    rw [OrderClose.tailCode,dite_eq_right ne]
    have load : rawLoadU8 x s = .ok (s.mem x) s := rfl
    rw [bind load]
    split
    · exact ⟨2040,rfl,Or.inr rfl⟩
    · obtain ⟨z,step⟩ := next s x
      rw [bind step]
      exact ih z

theorem control (bytes : BytesAt s (dataPtr y) b.raw.data)
    (signer : Address.Stored s (keyPtr x) a.raw.account.key)
    (wide : 109 ≤ b.raw.data.length) :
    OrderClose.authorized x y n e.height s = .ok () t ↔
      n = 2 ∧ Authorized e a b ∧ t = s := by
  have version : s.readU8 (dataPtr y+8) = byte b.raw 8 := AccountImage.asByte bytes 8 (by omega)
  have name : readPubkey s (dataPtr y+74) = readPubkey s (keyPtr x) ↔
      key b.raw 74 = a.raw.account.key :=
    AccountImage.keyEq (AccountImage.asKey bytes 74 (by omega)) signer.bytes.data
  have mask : s.readU16 (dataPtr y+107) = 0 ↔ Active b.raw = 0 := by
    rw [← UInt16.toNat_inj,Active,← OwnerRead.read16 bytes 107 (by omega)]
    rfl
  by_cases eq : n = 2
  · subst n
    simp [OrderClose.authorized,bind_ok_iff,OwnerContext.one,require_ok_iff,requireKeyEq_ok_iff,
      loadU8,rawLoadU8,loadU16,rawLoadU16,Authorized,name,mask,and_assoc]
    intro _ _ _ _
    exact (congrArg (· = 1) version).to_iff
  · simp [OrderClose.authorized,bind_ok_iff,require_ok_iff,
      loadU8,rawLoadU8,eq,SolanaM.fail]

end Program.OrderAuthority
