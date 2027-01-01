import CancelDistinctWire

namespace Program.CancelDistinctDebit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelAliasWindow (Window)
open GovernInput (Frame)
variable {s t w bank : SvmState} {ctx p len : Ptr}
variable {xs : List SerializedAccSpec} {m : Nat}
open BankTable (descriptor)
open CollectTable (input)
variable {i : Ptr} {raw : Raw} {k : Key}
open AccountView (dataPtr)
open CancelPriorInput (Input)
open CancelIsolatedPath (prior)
open PlacementContext (base)
variable {bs : Bytes}
variable {idx j : Nat}
open BankFundSpace (monotone)

variable (h : BankObserved.Input s p xs len) (fr : Frame s w m)
    (index : idx < xs.length) (orig : (descriptor xs idx).isDup = false)
    (write : StoreImage.Updated w t (dataPtr (accPtr p xs idx)) bs)
    (width : bs.length = (descriptor xs idx).dataLen.toNat)
include h fr index orig write width

theorem renewed (win : Window s w p xs len ctx m) (hi : ctx.toNat+424 ≤ 0x400000000)
    (eq : t.stackSp = w.stackSp) (space : 248 ≤ t.stackSp.toNat) :
    Window (input t) t p xs len ctx (0x400000000-t.stackSp.toNat) := by
  have lo := win.lo
  have low : t.stackSp.toNat ≤ 0x400000000 := by rw [eq];omega
  have bank : BankObserved.Input t p xs len :=
    ⟨CancelDistinctWire.serialized h fr index orig write width,low,space⟩
  have start := BankSpan.bounds h.wire (BankTable.member index) orig
  have high : 0x400000000 ≤ (dataPtr (accPtr p xs idx)).toNat := by
    rw [start.data]
    exact Nat.le_trans start.base (Nat.le_add_right ..)
  have same (k : Nat) (bound : k ≤ 152) :
      t.readU64 (ctx+UInt64.ofNat k) = w.readU64 (ctx+UInt64.ofNat k) := by
    have off : (ctx+UInt64.ofNat k).toNat = ctx.toNat+k := u64_add_ofNat_toNat_noWrap (by omega)
    apply MemBytes.readU64_of_mem_eq (by omega)
    exact fun j _ lt => write.frame j (by unfold inSpanNat;omega)
  have size : t.readU64 (ctx+24) = w.readU64 (ctx+24) := same 24 (by decide)
  have first : t.readU64 (ctx+152) = w.readU64 (ctx+152) := same 152 (by decide)
  have mask : t.readU64 (ctx+32) = w.readU64 (ctx+32) := same 32 (by decide)
  exact ⟨⟨⟨BankWithdrawalSlot.input bank,Nat.le_refl _,by change 248 ≤ 0x400000000;decide⟩,
    ⟨by change _ = 0x400000000;omega,fun _ _ => rfl,rfl⟩,win.view.many,win.view.cap,
    size.trans win.view.size,first.trans win.view.start,by change _ ≤ 0x400000000;omega,
    by rw [mask];exact win.view.prior⟩,by rw [eq];exact lo,by change _ ≤ 0x400000000;omega⟩

theorem fixed (lt : j < idx) (image : BytesAt s (dataPtr (accPtr p xs j)) raw.data)
    (prior : (descriptor xs j).isDup = false)
    (lenEq : raw.data.length = (descriptor xs j).dataLen.toNat) :
    BytesAt t (dataPtr (accPtr p xs j)) raw.data := by
  have left := BankSpan.bounds h.wire (BankTable.member (Nat.lt_trans lt index)) prior
  have right := BankSpan.bounds h.wire (BankTable.member index) orig
  have bound := monotone h (i:=j+1) lt (Nat.le_of_lt index)
  have := left.limit
  have := left.data
  have := left.base
  have := right.data
  have := h.low
  apply FundEvent.move image
  intro x ge endAt
  exact (write.frame x (by unfold inSpanNat;rw [width];omega)).trans (fr.keep x (by omega))

end Program.CancelDistinctDebit
