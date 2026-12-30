import BankSlot

namespace Program.BankPair
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
variable {s t : SvmState} {p q len : Ptr} {a d : SerializedAccSpec} {xs : List SerializedAccSpec}
    {i j : Nat} {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

open BankWire OwnerAdmission
def first (s : SvmState) (p : Ptr) (a d : SerializedAccSpec) :=
  raw s (signer p [a,d]) a

def second (s : SvmState) (p : Ptr) (a d : SerializedAccSpec) :=
  raw s (acc p [a,d]) d

structure Invocation (s : SvmState) (p : Ptr) (a d : SerializedAccSpec) (len : Ptr) (r : Runtime) : Prop where
  wire : ValidSerializedInput s p [a,d] len
  owner : a.isDup = false
  margin : d.isDup = false
  size : d.dataLen.toNat = 1698
  program : BankWire.program s p [a,d] len = r.clearing
  aligned : OwnerClock.Aligned s
  service : r.derive (parentSeed (first s p a d) (second s p a d)) (byte (second s p a d) 9) =
    Address.margin s (signer p [a,d]) (acc p [a,d]) (OwnerPair.program p [a,d] len)

variable (h : Invocation s p a d len r)
include h

theorem inputs : OwnerPair.Linked s p [a,d] r (first s p a d) (second s p a d) len
    (message s p [a,d] len) ∧
    (OwnerEntry.parent p [a,d]).toNat+1698 ≤ (OwnerPair.message p [a,d]).toNat := by
  have low := h.aligned.below
  have space := h.aligned.space
  obtain ⟨owner,_⟩ := BankSlot.setup h.wire low (i := 0) rfl h.owner
  obtain ⟨ma,order⟩ := BankSlot.setup h.wire low (i := 1) rfl h.margin
  obtain ⟨above,ix,clearing⟩ := BankLayout.instruction h.wire low
  rw [h.program] at clearing
  rw [h.size] at order
  have sz : (second s p a d).data.length = 1698 :=
    (length s _ d.dataLen.toNat).trans h.size
  exact ⟨⟨h.wire,rfl,length ..,ix,sz,ma.data,by omega,Nat.le_trans low ma.high,above,owner.info.marker,
      owner.signer,ma.writable,clearing,owner.info.address.bytes.data,ma.info,h.service⟩,order⟩

omit h in
theorem flags :
    (first s p a d).signer = true ↔ a.isSigner ≠ 0 := bne_iff_ne

omit h in
theorem writable :
    (second s p a d).account.writable = true ↔ d.isWritable ≠ 0 := bne_iff_ne

end Program.BankPair
