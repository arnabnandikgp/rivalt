import BankLayout
import GovernInput

namespace Program.BankSlot
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
variable {s t : SvmState} {p q len : Ptr} {a d : SerializedAccSpec} {xs : List SerializedAccSpec}
    {i j : Nat} {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

open BankWire

structure Slot (s : SvmState) (q : Ptr) (m : Raw) (lamports : Ptr) : Prop where
  info : OwnerAdmission.Meta s q m
  data : BytesAt s (AccountView.dataPtr q) m.data
  high : ACC_MEM_LO.toNat ≤ (AccountView.dataPtr q).toNat
  signer : s.readU8 (q+ABI.accIsSignerOffset) ≠ 0 ↔ m.signer = true
  writable : s.readU8 (q+ABI.accIsWritableOffset) ≠ 0 ↔ m.account.writable = true
  executable : s.readU8 (q+ABI.accIsExecutableOffset) ≠ 0 ↔ m.executable = true
  balance : s.readU64 (q+ABI.accLamportsOffset) = lamports
  flag : s.stackSp.toNat ≤ (q+ABI.accIsWritableOffset).toNat

theorem setup (h : ValidSerializedInput s p xs len) (lo : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (atIndex : xs[i]? = some a) (original : a.isDup = false) :
    let q := accPtr p xs i
    Slot s q (raw s q a) a.lamports ∧
    (AccountView.dataPtr q).toNat+a.dataLen.toNat ≤ (OwnerPair.message p xs).toNat := by
  let q := accPtr p xs i
  obtain ⟨valid,start,room,order,limit⟩ := BankLayout.slot h atIndex original
  rw [ValidAccSlot,ite_eq_right (by simp [original])] at valid
  obtain ⟨marker,sign,write,exec,key,owner,balance,size,_⟩ := valid
  have offset (k : Nat) (le : k ≤ 88) : (q+UInt64.ofNat k).toNat = q.toNat+k :=
    u64_add_ofNat_toNat_noWrap (by unfold q;omega)
  have addr : (AccountView.keyPtr q).toNat = q.toNat+8 := offset 8 (by decide)
  have prog : (AccountView.ownerPtr q).toNat = q.toNat+40 := offset 40 (by decide)
  have word : (q+ABI.accDataLenOffset).toNat = q.toNat+80 := offset 80 (by decide)
  have flags : (q+ABI.accIsWritableOffset).toNat = q.toNat+2 := offset 2 (by decide)
  have data : (AccountView.dataPtr q).toNat = q.toNat+88 := offset 88 (by decide)
  change ACC_MEM_LO.toNat ≤ q.toNat at start
  change q.toNat+88+a.dataLen.toNat < 2^64 at limit
  change q.toNat+88+a.dataLen.toNat ≤ _ at room
  change Slot s q _ _ ∧ (AccountView.dataPtr q).toNat + _ ≤ _
  refine ⟨⟨⟨by omega,marker,?_,?_,?_,by omega⟩,image (by omega),by omega,?_,?_,?_,balance,by omega⟩,by omega⟩
  · change Address.Stored s (AccountView.keyPtr (accPtr p xs i)) (identity a.key)
    rw [← key]
    exact stored (by change _ ≤ (AccountView.keyPtr q).toNat;omega)
      (by change (AccountView.keyPtr q).toNat+32 ≤ _;omega)
  · change Address.Stored s (AccountView.ownerPtr (accPtr p xs i)) (identity a.owner)
    rw [← owner]
    exact stored (by change _ ≤ (AccountView.ownerPtr q).toNat;omega)
      (by change (AccountView.ownerPtr q).toNat+32 ≤ _;omega)
  · change BytesAt s (q+ABI.accDataLenOffset) (encode 8 (bytes s (AccountView.dataPtr q) a.dataLen.toNat).length)
    rw [length]
    exact ⟨by rw [width];omega,Output.word64 (congrArg UInt64.toNat size)⟩
  · rw [sign];exact bne_iff_ne.symm
  · rw [write];exact bne_iff_ne.symm
  · rw [exec];exact bne_iff_ne.symm

theorem Slot.image (v : Slot s q m len) (lo : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (off : m.executable = false) : GovernInput.Image s q m :=
  ⟨v.info,Nat.le_trans lo v.high,v.data,v.writable,v.flag,off⟩

end Program.BankSlot
