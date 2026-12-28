import BankSpan
import OwnerSend

namespace Program.BankTriple
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire OwnerAdmission OwnerEntry
variable {s t : SvmState} {p len : Ptr} {a b d : SerializedAccSpec}
    {r : Runtime} {xs : List SerializedAccSpec} {i : Nat}

/-! A shared account projection for owner operations with three
accounts. No authorization or financial decision is assumed. -/
abbrev owner (s : SvmState) (p : Ptr) (a b d : SerializedAccSpec) :=
  raw s (signer p [a,b,d]) a

abbrev margin (s : SvmState) (p : Ptr) (a b d : SerializedAccSpec) :=
  raw s (acc p [a,b,d]) b

abbrev target (s : SvmState) (p : Ptr) (a b d : SerializedAccSpec) :=
  raw s (OwnerThree.other p [a,b,d]) d

structure Input (s : SvmState) (p : Ptr) (a b d : SerializedAccSpec) (len : Ptr) (r : Runtime) : Prop where
  wire : ValidSerializedInput s p [a,b,d] len
  one : a.isDup = false
  two : b.isDup = false
  three : d.isDup = false
  size : b.dataLen.toNat = 1698
  program : BankWire.program s p [a,b,d] len = r.clearing
  space : 104 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  service : r.derive (parentSeed (owner s p a b d) (margin s p a b d)) (byte (margin s p a b d) 9) =
    Address.margin s (signer p [a,b,d]) (acc p [a,b,d]) (OwnerPair.program p [a,b,d] len)

variable (h : Input s p a b d len r)
include h

theorem firstBound :
    BankSpan.Bounds (acc p [a,b,d]) (OwnerThree.other p [a,b,d]) 1698 := by
  have bound := BankSpan.bounds h.wire (i := 1) rfl h.two
  rw [h.size] at bound
  exact bound

theorem lastBound :
    BankSpan.Bounds (OwnerThree.other p [a,b,d]) (afterAccsPtr p [a,b,d]) d.dataLen.toNat :=
  BankSpan.bounds h.wire (i := 2) rfl h.three

theorem signerKey :
    Address.Stored s (AccountView.keyPtr (signer p [a,b,d])) (owner s p a b d).account.key :=
  (BankSlot.setup h.wire h.below (i := 0) rfl h.one).1.info.address

theorem view :
    OwnerThree.InputView s p [a,b,d] r (owner s p a b d) (margin s p a b d)
      (target s p a b d) len (message s p [a,b,d] len) := by
  have o := (BankSlot.setup h.wire h.below (i := 0) rfl h.one).1
  have m := (BankSlot.setup h.wire h.below (i := 1) rfl h.two).1
  obtain ⟨c,last⟩ := BankSlot.setup h.wire h.below (i := 2) rfl h.three
  obtain ⟨_,ix,pid⟩ := BankLayout.instruction h.wire h.below
  rw [h.program] at pid
  have size : (margin s p a b d).data.length = 1698 := (length ..).trans h.size
  have endAt : (OwnerThree.second p [a,b,d]).toNat + (target s p a b d).data.length ≤
      (OwnerPair.message p [a,b,d]).toNat := by
    change _ + (bytes _ _ _).length ≤ _
    rw [length]
    exact last
  exact ⟨h.wire,rfl,length ..,ix,o.info.marker,o.signer,
    ⟨size,m.data,h.space,Nat.le_trans h.below m.high,m.writable,pid,o.info.address.bytes.data,
      m.info,h.service⟩,c.info,c.writable,c.flag,c.data,
    (BankSpan.disjoint (firstBound h) (lastBound h)).2,endAt⟩

theorem layout {used : Nat} (room : 240+used < s.stackSp.toNat) (align : s.stackSp.toNat % 8 = 0) :
    OwnerMove.Layout s p [a,b,d] ⟨s.slot.toNat,s.unixTimestamp.toBitVec.toInt⟩ used :=
  ⟨room,h.below,align,rfl,(BankSpan.before (firstBound h)).1,
    (BankSpan.disjoint (firstBound h) (lastBound h)).1,(BankSpan.before (lastBound h)).1⟩

end Program.BankTriple
