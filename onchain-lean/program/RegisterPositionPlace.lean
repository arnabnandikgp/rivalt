import RegisterPosition

namespace Program.RegisterPositionPlace
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateBank RegisterPosition RegisterPositionWrite RegisterFrame

/-! Preserve the earlier writes while the position shard is computed.
After the last store the record carries the exact selected shard. -/

structure Input (s : SvmState) (g l pos d : Ptr) (a p : Raw) : Prop where
  layout : Layout s g d
  lay : BytesAt s l a.data
  key : Address.Stored s (AccountView.keyPtr pos) p.account.key
  size : a.data.length = 64
  version : byte a 8 = 7
  room : 80 < s.stackSp.toNat
  aligned : (RegisterSlices.base s).toNat % 8 = 0
  id : s.stackSp.toNat ≤ (l+42).toNat
  ver : s.stackSp.toNat ≤ (l+8).toNat
  before : l.toNat+64 ≤ (AccountView.dataPtr d).toNat
  keyEnd : (AccountView.keyPtr pos).toNat+32 ≤ (AccountView.dataPtr d).toNat

variable {s : SvmState} {g l pos d : Ptr} {a p : Raw} {b : UInt8}

abbrev temp (a p : Raw) (b : UInt8) := pending p.account.key (field a 10 32) (field a 42 4) b
def assign (l pos d : Ptr) : SolanaM Unit := do
  storeU16 (AccountView.dataPtr d) 79 (← Register.shard l pos)

theorem last (h : Input s g l pos d a p)
    (image : BytesAt s (AccountView.dataPtr d) (temp a p b)) :
    (¬ RegisterShard.valid (count a) → assign l pos d s = .err 6021 s) ∧
    (RegisterShard.valid (count a) →
      ∃ post, assign l pos d s = .ok () post ∧ Saved s post g d (data a p b)) := by
  obtain ⟨_,domLen⟩ := RegisterWrite.slice h.lay 10 32 (by rw [h.size];decide) (by decide)
  obtain ⟨id,idLen⟩ := RegisterWrite.slice h.lay 42 4 (by rw [h.size];decide) (by decide)
  have version : s.mem (l+8) = byte a 8 := AccountImage.asByte h.lay 8 (by rw [h.size];decide)
  have im : RegisterSlices.Image s l pos p.account.key (field a 42 4) :=
    ⟨h.room,h.aligned,h.key,id,idLen,version.trans h.version,h.id,h.ver⟩
  have n : (s.readU16 (l+54)).toNat = count a := OwnerRead.read16 h.lay 54 (by rw [h.size];decide)
  simp only [assign,Bind.bind,SolanaM.bind,RegisterShard.step im,n]
  refine ⟨fun bad => ?_, fun good => ?_⟩
  · rw [ite_eq_right bad]
  rw [ite_eq_left good]
  have frame := (RegisterShard.response im).2.2
  have above := h.layout.dst
  have right := h.layout.right
  have copy := OwnerScratch.keepInput image (by omega) (GovernInput.below frame)
  have valid := (RegisterProof.shardCapacity (s.readU16 (l+54))).mpr (by rw [n];exact good)
  have value := (RegisterProof.shardRange _ (RegisterPosition.word a p) valid).1
  rw [n] at value
  have selected : RegisterShard.selected p.account.key (field a 42 4) (s.readU16 (l+54)) = chosen a p :=
    UInt16.toNat_inj.mp (value.trans (range p good).1.symm)
  rw [selected]
  have done := RegisterPositionWrite.finish copy domLen idLen (chosen a p)
  have same : Updated s s (AccountView.dataPtr d) (temp a p b) := ⟨image,fun _ _ => rfl,rfl⟩
  refine ⟨_,rfl,settled h.layout rfl same frame done ?_⟩
  simp [temp,pending,pre,data,RegisterExec.record,RegisterExec.base,RegisterExec.prefixBytes,asBytes,
    domLen,idLen,width,Creation.zeros]

theorem middle (h : Input s g l pos d a p)
    (im : BytesAt s (AccountView.dataPtr d) (RegisterExec.base p.account.key b)) :
    ∃ t, fields d l s = .ok () t ∧ Updated s t (AccountView.dataPtr d) (temp a p b) ∧
      Input t g l pos d a p ∧ t.stackSp = s.stackSp := by
  obtain ⟨dom,domLen⟩ := RegisterWrite.slice h.lay 10 32 (by rw [h.size];decide) (by decide)
  obtain ⟨id,idLen⟩ := RegisterWrite.slice h.lay 42 4 (by rw [h.size];decide) (by decide)
  have left := h.before
  have limit := (AccountView.dataPtr d).toNat_lt
  have atDom : (l+10).toNat = l.toNat+10 := u64_add_ofNat_toNat_noWrap (k := 10) (by omega)
  have atId : (l+42).toNat = l.toNat+42 := u64_add_ofNat_toNat_noWrap (k := 42) (by omega)
  obtain ⟨t,op,w,sp⟩ := written im dom domLen id idLen (.inr (by omega)) (.inr (by omega))
  have copy := CreateStore.preserved w h.lay (.inr (by rw [h.size];exact left))
  have key := CreateStore.preserved w h.key.bytes (.inr (by rw [width];exact h.keyEnd))
  refine ⟨t,op,w,?_,sp⟩
  exact ⟨⟨by rw [sp];exact h.layout.payer,by rw [sp];exact h.layout.dst,
    h.layout.left,h.layout.right⟩,copy,⟨by rw [sp];exact h.key.above,key⟩,h.size,h.version,
    by rw [sp];exact h.room,by unfold RegisterSlices.base;rw [sp];exact h.aligned,
    by rw [sp];exact h.id,by rw [sp];exact h.ver,left,h.keyEnd⟩

theorem together {w t post : SvmState} {g d : Ptr} {xs ys : Bytes}
    (first : Saved w t g d xs) (second : Saved t post g d ys)
    (height : t.stackSp.toNat ≤ w.stackSp.toNat) (len : xs.length = ys.length) :
    Saved w post g d ys := by
  refine ⟨second.data,second.payer.trans first.payer,second.dest.trans first.dest,
    second.silent.trans first.silent,?_⟩
  intro q above apart
  rw [second.outside q (by omega) apart,first.outside q above (by rw [len];exact apart)]

structure Context (t : SvmState) (g lay ma pos d pid : Ptr) (e : Env) (a m p : Raw) : Prop where
  checks : RegisterPositionGuard.View t lay ma pos pid e a m p
  layout : Layout t g d
  key : Address.Stored t (AccountView.keyPtr pos) p.account.key
  room : 400 < t.stackSp.toNat
  aligned : t.stackSp.toNat % 8 = 0
  before : (AccountView.dataPtr lay).toNat+64 ≤ (AccountView.dataPtr d).toNat
  keyEnd : (AccountView.keyPtr pos).toNat+32 ≤ (AccountView.dataPtr d).toNat

theorem verified {t u : SvmState} {lay ma pid : Ptr} {e : Env} {m : Raw}
    (h : Context t g lay ma pos d pid e a m p)
    (ok : RegisterPositionGuard.guards lay ma pos pid t = .ok () u) :
    Input u g (AccountView.dataPtr lay) pos d a p := by
  have spec := RegisterPositionGuard.checked h.checks
  have frame := spec.frame _ ok
  have info := GovernInput.after h.checks.layout.info frame
  have accepted := (spec.iff.mp ⟨u,ok⟩).1
  rw [Registry.layoutOK,GovernContract.record_iff] at accepted
  have ver := accepted.2.2.2.2.1
  have level := frame.level
  have room := h.room
  have size : 80 < u.stackSp.toNat := by omega
  have align := h.aligned
  have top := RegisterSlices.top size
  have before := h.before
  have limit := (AccountView.dataPtr d).toNat_lt
  have above := info.above
  have atId : (AccountView.dataPtr lay+42).toNat = (AccountView.dataPtr lay).toNat+42 :=
    u64_add_ofNat_toNat_noWrap (k := 42) (by omega)
  have atV : (AccountView.dataPtr lay+8).toNat = (AccountView.dataPtr lay).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  exact ⟨⟨by have := h.layout.payer;omega,by have := h.layout.dst;omega,
    h.layout.left,h.layout.right⟩,info.bytes,GovernInput.keyAfter h.key frame,
    h.checks.layout.size,ver,size,by omega,by omega,by omega,before,h.keyEnd⟩

theorem result {w t u : SvmState} {lay ma pid : Ptr} {e : Env} {m : Raw}
    (h : Context t g lay ma pos d pid e a m p) (level : t.stackSp = w.stackSp)
    (im : Updated w t (AccountView.dataPtr d) (RegisterExec.base p.account.key b))
    (ok : RegisterPositionGuard.guards lay ma pos pid t = .ok () u) :
    (¬ RegisterShard.valid (count a) → ∃ v, complete lay pos d u = .err 6021 v) ∧
    (RegisterShard.valid (count a) →
      ∃ post, complete lay pos d u = .ok () post ∧ Saved w post g d (data a p b)) := by
  have input := verified h ok
  have frame := (RegisterPositionGuard.checked h.checks).frame _ ok
  have above := h.layout.dst
  have right := h.layout.right
  have hdr := OwnerScratch.keepInput im.data (by omega) (GovernInput.below frame)
  obtain ⟨v,step,out,ctx,sp⟩ := middle input hdr
  have size := h.checks.layout.size
  have len : (temp a p b).length = 124 := by
    simp [temp,pending,pre,RegisterExec.base,RegisterExec.prefixBytes,asBytes,field,size,width,Creation.zeros]
  have first := settled h.layout level im frame out (by
    rw [len];simp [RegisterExec.base,RegisterExec.prefixBytes,asBytes,width,Creation.zeros])
  obtain ⟨refuse,pass⟩ := last ctx out.data
  simp only [complete,Bind.bind,SolanaM.bind,step]
  constructor
  · exact fun bad => ⟨v,refuse bad⟩
  · intro valid
    obtain ⟨post,done,saved⟩ := pass valid
    exact ⟨post,done,together first saved (by rw [sp,← level];have := frame.level;omega)
      (by rw [len];simp [data,RegisterExec.record,RegisterExec.prefixBytes,asBytes,field,size,width,Creation.zeros])⟩

end Program.RegisterPositionPlace
