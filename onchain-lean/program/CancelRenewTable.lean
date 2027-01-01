import CancelRenewKeys

namespace Program.CancelRenewTable
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame compose after)
open AccountView (keyPtr dataPtr)
open CollectView (View Effect)
open CollectTable (input)
open CancelIsolatedIndex (cursor count rest)
open CancelIsolatedBank (position)
open CancelWalkBank (Tail)
open BankTable (descriptor record)
open BankWithdrawalTable (segment)
variable {s t u v w z post : SvmState} {p len ctx a i held : Ptr} {xs : List SerializedAccSpec}
    {keys : Nat → Key} {n m j : Nat} {used : List Key} {bits : Ptr} {ip : Raw}
open CancelRenewKeys (names known tracked table)
open CancelMovementSlot (changed)

def writes (i : Ptr) (j : Nat) := j = 7+i.toNat

structure Edit (s w t : SvmState) (p len i held : Ptr) (xs : List SerializedAccSpec) : Prop where
  bank : BankTable.Table s p xs len
  initial : 248 ≤ s.stackSp.toNat
  frame : CollectSearch.Stable s w
  index : 7+i.toNat < xs.length
  width : (position s p xs i).data.length = 157
  update : StoreImage.Updated w t (dataPtr (cursor p xs i)) (changed (position s p xs i) held).data
  level : t.stackSp = w.stackSp

variable (h : Edit s w t p len i held xs)
include h

theorem serialized : BankRetain.Preserved (input s) t p xs len (writes i) := by
  have bank : BankObserved.Input s p xs len :=
    ⟨h.bank.wire,h.bank.below,h.initial⟩
  have tab : BankTable.Table (input s) p xs len :=
    ⟨BankWithdrawalSlot.input bank,Nat.le_refl _,h.bank.original⟩
  apply BankRetain.preserve tab
  intro j ge outside
  have width : (changed (position s p xs i) held).data.length =
      (descriptor xs (7+i.toNat)).dataLen.toNat :=
    (CancelMovementSlot.preserved h.width held).1.trans (h.width.symm.trans BankTable.size)
  refine (h.update.frame j ?_).trans (h.frame j ge)
  rw [width]
  exact outside _ h.index rfl

theorem words (view : View w ctx (rest s p xs) used) (high : 0x400000000 ≤
    (dataPtr (cursor p xs i)).toNat) (off : Nat) (limit : off ≤ 152) :
    t.readU64 (ctx+UInt64.ofNat off) = w.readU64 (ctx+UInt64.ofNat off) := by
  have top := view.hi
  have pos : (ctx+UInt64.ofNat off).toNat = ctx.toNat+off :=
    u64_add_ofNat_toNat_noWrap (by omega)
  apply MemBytes.readU64_of_mem_eq (by omega)
  intro j _ lt
  exact h.update.frame j (by unfold inSpanNat;omega)

theorem renewed (suffix : Tail xs keys) (view : View w ctx (rest s p xs) used)
    (start : w.readU64 (ctx+152) = accPtr p xs 7)
    (high : 0x400000000 ≤ (dataPtr (cursor p xs i)).toNat)
    (room : 248 ≤ t.stackSp.toNat) :
    View t ctx (rest t p xs) used := by
  have cap := view.hi
  have lo := view.lo
  have post : BankObserved.Input t p xs len :=
    ⟨(serialized h).serialized,by rw [h.level];change _ ≤ 0x400000000;omega,room⟩
  have size : t.readU64 (ctx+24) = w.readU64 (ctx+24) := words h view high 24 (by decide)
  have mask : t.readU64 (ctx+32) = w.readU64 (ctx+32) := words h view high 32 (by decide)
  have atStart : t.readU64 (ctx+152) = w.readU64 (ctx+152) := words h view high 152 (by decide)
  have extent := h.index
  refine ⟨by rw [h.level];exact lo,cap,?_,?_,?_,?_,?_,known s t p xs view.known⟩
  · rw [atStart,start]
    exact table post suffix (Nat.le_refl _) (by omega)
  · rw [size,view.size,CancelIsolatedIndex.length,CancelIsolatedIndex.length]
  · rw [CancelIsolatedIndex.length,← CancelIsolatedIndex.length (s:=s) (p:=p)]
    exact view.cap
  · rw [← names s t]
    exact view.distinct
  · rw [mask]
    exact tracked s t p xs view.tracked

end Program.CancelRenewTable
