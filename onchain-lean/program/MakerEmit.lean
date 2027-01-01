import MakerRule
import GovernEmit

namespace Program.MakerEmit
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open EventBuffer
variable {s : SvmState} {book price : Ptr} {e : MakerRule.Env} {q : Terms} {b : Raw}

structure Input (s : SvmState) (book price : Ptr) (e : MakerRule.Env) (q : Terms) (b : Raw) : Prop where
  room : 104 ≤ s.stackSp.toNat
  name : BytesAt s (AccountView.keyPtr book) (Governance.asBytes b.account.key)
  payload : BytesAt s (price+42) (body e q)
  keyLow : s.stackSp.toNat ≤ (AccountView.keyPtr book).toNat
  dataLow : s.stackSp.toNat ≤ (price+42).toNat

theorem emitted (h : Input s book price e q b) :
    ∃ post, MakerPublish.emit book price s = .ok () post ∧ GovernEmit.Emits s post (event e q b) := by
  let p := s.stackSp-104
  let dst := p+16
  have room := h.room
  have lev : p.toNat+104 = s.stackSp.toNat := by
    unfold p
    rw [u64_sub_toNat_noWrap (by change 104 ≤ _;omega),show (104:Ptr).toNat = 104 by rfl]
    omega
  have a := startAt 104 s p (by omega)
  have first := wide a p dst (by simp) (by decide)
  have second := wide first (p+8) 81 (by simp [width]) (by simp [width])
  have tag := wide second dst 0x8cb3c0198533b6a1 (by simp [width,dst]) (by simp [width])
  have ver := single tag (dst+8) 1 (by simp [width,dst,UInt64.add_assoc]) (by simp [width])
  obtain ⟨name,head⟩ := copyAt ver h.name h.keyLow (dst+9) 32
    (by simp [width,dst,UInt64.add_assoc]) (by simp [Governance.asBytes,width])
    (by decide) (by simp [width])
  obtain ⟨data,record⟩ := copyAt head h.payload h.dataLow (dst+41) 40
    (by simp [width,dst,UInt64.add_assoc,Governance.asBytes]) (lengths e q b).1
    (by decide) (by simp [width,Governance.asBytes])
  let st := ((({s with stackSp := p}.writeU64 p dst).writeU64 (p+8) 81).writeU64 dst
    0x8cb3c0198533b6a1).writeU8 (dst+8) 1
  let last := OwnerBytes.afterCopy (OwnerBytes.afterCopy st (dst+9) (AccountView.keyPtr book) 32)
    (dst+41) (price+42) 40
  have buf : Sized 104 s last p (descriptor p 81 ++ event e q b) := by
    simp only [descriptor,event,List.nil_append,List.append_assoc] at record ⊢
    exact record
  have logged := finishAt 81 (by decide) buf (lengths e q b).2
  refine ⟨_,?_,OwnerEmit.loggedTrace _ buf.trace,buf.keeps⟩
  have alloc : stackAlloc 104 s = .ok p {s with stackSp := p} := rfl
  unfold dst at name data
  simp only [MakerPublish.emit,Bind.bind,SolanaM.bind,alloc,storeU64,rawStoreU64,storeU8,rawStoreU8,
    UInt64.add_zero,name,data]
  exact logged

end Program.MakerEmit
