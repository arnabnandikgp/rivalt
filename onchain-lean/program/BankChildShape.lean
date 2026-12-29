import BankChildReceipt

namespace Program.BankChildShape
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTriple OwnerAdmission
variable {r : Runtime} {a b d : SerializedAccSpec}

structure Context (s : SvmState) (p : Ptr) (a b d : SerializedAccSpec) (len : Ptr) (r : Runtime) : Prop where
  wire : ValidSerializedInput s p [a,b,d] len
  receiver : BankWire.program s p [a,b,d] len = r.clearing
  space : 224 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  service : a.isDup = false → b.isDup = false → d.isDup = false → b.dataLen.toNat = 1698 →
    r.derive (parentSeed (owner s p a b d) (margin s p a b d)) (byte (margin s p a b d) 9) =
      Address.margin s (signer p [a,b,d]) (acc p [a,b,d]) (OwnerPair.program p [a,b,d] len)

variable (h : Context s p a b d len r)
include h

theorem base {fault bytes : Ptr} (ok : Owner.requireMargin (signer p [a,b,d]) (acc p [a,b,d])
      (OwnerPair.program p [a,b,d] len) fault s = .ok () t)
    (mark : t.mem (OwnerThree.other p [a,b,d]) = ABI.nonDupMarker)
    (size : t.readU64 (OwnerThree.other p [a,b,d]+ABI.accDataLenOffset) = bytes)
    (sign : s.mem (accPtr p [a,b,d] 0) = ABI.nonDupMarker) :
    BankTriple.Input s p a b d len r ∧ d.dataLen.toNat = bytes.toNat ∧
      b.isWritable ≠ 0 := by
  obtain ⟨auth,checked,_⟩ := (OwnerEntry.marginCheck ..).mp ok
  obtain ⟨unique,write,_,width,_⟩ := auth
  have sa : ValidAccSlot s (accPtr p [a,b,d] 0) a := h.wire.slotsValid 0 (by simp)
  have sb : ValidAccSlot s (accPtr p [a,b,d] 1) b := h.wire.slotsValid 1 (by simp)
  have sd : ValidAccSlot s (accPtr p [a,b,d] 2) d := h.wire.slotsValid 2 (by simp)
  have one := BankShape.original sa sign
  have two := BankShape.original sb unique
  rw [ValidAccSlot,ite_eq_right (by simp [two])] at sb
  have widthEq := sb.2.2.2.2.2.2.2.1.symm.trans width
  have bw : b.dataLen.toNat = 1698 := by rw [widthEq]; rfl
  have room : 104 ≤ s.stackSp.toNat := Nat.le_trans (by decide) h.space
  have frame := OwnerScratch.marginFrame s t _ _ _ room checked
  have above : s.stackSp.toNat ≤ (OwnerThree.other p [a,b,d]).toNat := by
    have lo := h.wire.aboveAccLo
    have atTwo := h.wire.accPtr_toNat (k := 2) (by simp)
    exact Nat.le_trans h.below (Nat.le_trans lo (by unfold OwnerThree.other; rw [atTwo]; omega))
  rw [frame.keep _ above] at mark
  have three := BankShape.original sd mark
  have input : BankTriple.Input s p a b d len r :=
    ⟨h.wire,one,two,three,bw,h.receiver,room,h.below,h.service one two three bw⟩
  have after := OwnerThree.after (BankTriple.view input) checked
  have lenEq := (readLength after.info d.dataLen (BankWire.length ..)).symm.trans size
  exact ⟨input,by rw [lenEq],fun z => write (sb.2.2.1.trans z)⟩

theorem records {fault bytes : Ptr} (ok : Owner.requireMargin (signer p [a,b,d]) (acc p [a,b,d])
      (OwnerPair.program p [a,b,d] len) fault s = .ok () t)
    (mark : t.mem (OwnerThree.other p [a,b,d]) = ABI.nonDupMarker)
    (flag : t.readU8 (OwnerThree.other p [a,b,d]+ABI.accIsWritableOffset) ≠ 0)
    (size : t.readU64 (OwnerThree.other p [a,b,d]+ABI.accDataLenOffset) = bytes)
    (sign : s.mem (accPtr p [a,b,d] 0) = ABI.nonDupMarker) :
    BankTriple.Input s p a b d len r ∧ d.dataLen.toNat = bytes.toNat ∧
      b.isWritable ≠ 0 ∧ d.isWritable ≠ 0 := by
  obtain ⟨input,width,w⟩ := base h ok mark size sign
  have checked := ((OwnerEntry.marginCheck ..).mp ok).2.1
  have writes := (OwnerThree.after (BankTriple.view input) checked).writable.mp flag
  exact ⟨input,width,w,by simpa [BankTriple.target,raw] using writes⟩

theorem layout (ok : Owner.requireMargin (signer p [a,b,d]) (acc p [a,b,d])
      (OwnerPair.program p [a,b,d] len) 6006 s = .ok () t)
    (pos : Owner.requirePosition (acc p [a,b,d]) (OwnerThree.other p [a,b,d])
      (OwnerPair.program p [a,b,d] len) t = .ok () u)
    (sign : s.mem (accPtr p [a,b,d] 0) = ABI.nonDupMarker) :
    BankTriple.Input s p a b d len r ∧ d.dataLen.toNat = 157 ∧
      b.isWritable ≠ 0 ∧ d.isWritable ≠ 0 := by
  obtain ⟨⟨mark,flag,_,size,_⟩,_⟩ := OwnerPosition.accepted _ _ _ _ _ pos
  exact records h ok mark flag size sign

theorem headers {disc : Ptr}
    (req : OwnerThree.Request (message s p [a,b,d] len) len disc)
    (which : BankWireMany.triple ((message s p [a,b,d] len).take 8))
    (ok : OwnerWire.entry p s = .ok () t) :
    BankTriple.Input s p a b d len r ∧ d.dataLen.toNat = 157 ∧
      a.isSigner ≠ 0 ∧ b.isWritable ≠ 0 ∧ d.isWritable ≠ 0 := by
  rw [BankWireMany.forwarded h.wire req.length which (by simp)] at ok
  obtain ⟨marker,signed⟩ := OwnerEntry.ownerSigned h.wire rfl _ ok
  have bytes := (BankLayout.instruction h.wire h.below).2.1
  have discEq := (AccountImage.tagEq bytes (by rw [message,BankWire.length];exact req.length) disc).mpr req.tag
  rw [OwnerRoutes.entry h.wire rfl marker signed req.length,discEq] at ok
  simp only [OwnerRoutes.select,req.child,req.other,Bool.false_eq_true,ite_false,
    OwnerRoutes.child] at ok
  obtain ⟨⟨⟩,v,ma,rest⟩ := (bind_ok_iff ..).mp ok
  obtain ⟨⟨⟩,w,ip,_⟩ := (bind_ok_iff ..).mp rest
  obtain ⟨input,width,writes⟩ := layout h ma ip marker
  have sa : ValidAccSlot s (accPtr p [a,b,d] 0) a := h.wire.slotsValid 0 (by simp)
  rw [ValidAccSlot,ite_eq_right (by simp [input.one])] at sa
  exact ⟨input,width,fun z => signed (sa.2.1.trans z),writes⟩

end Program.BankChildShape
