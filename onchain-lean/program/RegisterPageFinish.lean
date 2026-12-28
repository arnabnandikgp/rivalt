import RegisterPageWrite
import RegisterPageEmit

namespace Program.RegisterPageFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage RegisterTree RegisterPage RegisterChildWrite CreateBank

structure Readback (w : SvmState) (x : Slots) (a d : Raw) (id : UInt64) : Prop where
  space : Space x 4393
  parent : BytesAt w (AccountView.dataPtr x.src) a.data
  terms : BytesAt w (x.msg+8) (encode 8 id.toNat)
  key : Address.Stored w (AccountView.keyPtr x.dst) d.account.key
  left : (AccountView.dataPtr x.src).toNat+34 ≤ (AccountView.keyPtr x.dst).toNat
  right : (AccountView.keyPtr x.dst).toNat+32 ≤ (AccountView.dataPtr x.dst).toNat
  room : 80 ≤ w.stackSp.toNat
  ownerAbove : w.stackSp.toNat ≤ (x.src+ABI.accLamportsOffset).toNat
  above : w.stackSp.toNat ≤ (x.g+ABI.accLamportsOffset).toNat

structure Posted (w post : SvmState) (x : Slots) (par : Raw) (data ev : Bytes) : Prop where
  payer : funds post x.g = funds w x.g
  parent : funds post x.src = funds w x.src
  dest : funds post x.dst = funds w x.dst
  writes : ∃ u, Saved w u x par data ∧ u.stackSp = w.stackSp ∧
    w.stackSp.toNat ≤ (AccountView.dataPtr x.src).toNat ∧ GovernEmit.Emits u post ev

theorem level {s t : SvmState} {p path : Ptr} (h : Register.mark p path s = .ok () t) :
    t.stackSp = s.stackSp := by
  simp only [Register.mark,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,storeU64,rawStoreU64,
    SvmStep.ok.injEq] at h
  rw [← h.2]
  rfl

theorem finish {w : SvmState} {x : Slots} {a d : Raw} {id : UInt64}
    (h : Readback w x a d id) (len : a.data.length = 34)
    (zero : BytesAt w (AccountView.dataPtr x.dst) (Creation.zeros 4393)) (b : UInt8) :
    (¬ valid a id → RegisterPage.finish x b w = .err 6021 w) ∧
    (valid a id → ∃ post, RegisterPage.finish x b w = .ok () post ∧
      Posted w post x (Registry.mark a (Registry.biased id.toNat)) (record a id b) (event a d id)) := by
  have check := step h.parent len h.terms
  simp only [RegisterPage.finish,Bind.bind,SolanaM.bind,check]
  refine ⟨fun bad => ?_,fun good => ?_⟩
  · rw [ite_eq_right bad]
  rw [ite_eq_left good]
  have mid := h.space.parent
  have dst := h.space.dest
  have above := h.above
  have payer := h.space.payer
  have left := h.left
  have right := h.right
  have limit := (AccountView.dataPtr x.dst).toNat_lt
  have top : (AccountView.dataPtr x.src+10).toNat = (AccountView.dataPtr x.src).toNat+10 :=
    u64_add_ofNat_toNat_noWrap (k := 10) (by omega)
  have base := OwnerDual.start h.parent zero (by omega)
  obtain ⟨t,op,mark,_⟩ := (RegisterProof.page h.parent len id).2
  have marked := (Registry.marked a (Registry.biased id.toNat) len).2.1
  have both := OwnerDual.leftStep base mark (marked.trans len.symm)
  obtain ⟨src,n⟩ := RegisterWrite.slice both.left 10 7 (by omega) (by decide)
  rw [RegisterChildWrite.identity len] at src n
  obtain ⟨u,write,out,sp⟩ := RegisterPageWrite.written (a := a) (p := AccountView.dataPtr x.src)
    id b both.right src n (by omega)
  have height := sp.trans (level op)
  have first := CreateStore.preserved mark h.key.bytes (.inl (by rw [marked];exact left))
  have key := CreateStore.preserved out first (.inr (by rw [width];exact right))
  have final := OwnerDual.rightStep both out ((size len id b).trans List.length_replicate.symm)
  have bank := saved h.space marked final
  have room := h.room
  obtain ⟨post,log,emit⟩ := RegisterPageEmit.emit (d := d) len (by rw [height];exact room)
    (by rw [height];omega) ⟨by rw [height];exact h.key.above,key⟩ out.data
  refine ⟨post,?_,(RegisterPageEmit.funds emit (by rw [height];omega) payer).trans bank.payer,
    (RegisterPageEmit.funds emit ?_ h.space.owner).trans bank.parent,
    (RegisterPageEmit.funds emit (by rw [height];omega) dst).trans bank.dest,u,bank,height,by omega,emit⟩
  · simp only [op,write,log]
  · rw [height]
    exact h.ownerAbove

end Program.RegisterPageFinish
