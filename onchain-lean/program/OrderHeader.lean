import OrderAddress

namespace Program.OrderHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Env Row Header)
open AccountView (dataPtr)
variable {s t : SvmState} {x y pid n : Ptr} {a b : Row} {e : Env}

theorem marker (op : OrderClose.header x y pid s = .ok () t) :
    s.mem y = ABI.nonDupMarker ∧ t = s := by
  simp [OrderClose.header,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,
    requireWritable_ok_iff,requireNonDup_ok_iff,requireKeyEq_ok_iff,AccountView.dataLen,
    loadU64,rawLoadU64,Owner.check,require_ok_iff,and_assoc] at op
  exact ⟨op.2.2.1,op.2.2.2.2.2.2.2.2⟩

theorem read (payer : BankSlot.Slot s x a.raw a.funds)
    (page : BankSlot.Slot s y b.raw b.funds)
    (id : Address.Stored s pid e.program)
    (size : s.readU64 (y+ABI.accDataLenOffset) = n) (width : n.toNat = b.raw.data.length) :
    OrderClose.header x y pid s = .ok () t ↔ Header e a b ∧ t = s := by
  have large : 109 ≤ n ↔ 109 ≤ b.raw.data.length := by
    rw [UInt64.le_iff_toNat_le,width]; rfl
  have disc (wide : 109 ≤ b.raw.data.length) :
      s.readU64 (dataPtr y) = 0xcb1bdbbd451a106e ↔
        b.raw.data.take 8 = [110,16,26,69,189,219,27,203] :=
    AccountImage.tagEq page.data (by omega) 0xcb1bdbbd451a106e
  simp [OrderClose.header,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,
    requireWritable_ok_iff,requireNonDup_ok_iff,requireKeyEq_ok_iff,AccountView.dataLen,
    loadU64,rawLoadU64,Owner.check,require_ok_iff,page.info.marker,
    AccountImage.keyEq page.info.program.bytes.data id.bytes.data,size,large,Header,and_assoc]
  rw [show (¬s.mem (x+ABI.accIsSignerOffset) = 0) ↔ a.raw.signer = true from payer.signer,
    show (¬s.mem (x+ABI.accIsWritableOffset) = 0) ↔ a.raw.account.writable = true from payer.writable,
    show (¬s.mem (y+ABI.accIsWritableOffset) = 0) ↔ b.raw.account.writable = true from page.writable]
  by_cases ok : 109 ≤ b.raw.data.length
  · have enough : 8 ≤ n := by rw [UInt64.le_iff_toNat_le,width];exact Nat.le_trans (by decide : 8 ≤ 109) ok
    simp only [enough,true_and,disc ok]
  · simp only [ok,false_and,and_false]

end Program.OrderHeader
