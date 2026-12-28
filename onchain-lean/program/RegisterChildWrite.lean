import RegisterChild
import CreateIsoWrite

namespace Program.RegisterChildWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateMarginStore RegisterChild RegisterTree CreateBank

/-! A child consumes no existing market capacity. It only marks its
parent bit and initializes an empty node with the same market, side and
shard. The same parent-bit argument applies to tick pages. -/

def Marked (a out : Raw) (path : Nat) :=
  out.data.take 26 = a.data.take 26 ∧ out.data.length = 34 ∧
    ∀ i, (word out 26).toNat.testBit i = true ↔ (word a 26).toNat.testBit i ∨ i = path%64

theorem identity {a : Raw} (len : a.data.length = 34) (path : Nat) :
    field (Registry.mark a path) 10 7 = field a 10 7 := by
  have kept := (Registry.marked a path len).1
  have cut (xs : Bytes) : (xs.drop 10).take 7 = ((xs.take 26).drop 10).take 7 := by
    simp [List.drop_take,List.take_take]
  unfold field
  rw [cut,kept,← cut]

structure Space (x : Slots) (n : Nat) : Prop where
  payer : (x.g+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr x.src).toNat
  owner : (x.src+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr x.src).toNat
  parent : (AccountView.dataPtr x.src).toNat+34 ≤ (x.dst+ABI.accLamportsOffset).toNat
  dest : (x.dst+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr x.dst).toNat
  tail : (AccountView.dataPtr x.dst).toNat+n ≤ (x.msg+8).toNat

structure Saved (w post : SvmState) (x : Slots) (a : Raw) (data : Bytes) : Prop where
  writes : OwnerDual.Both w post (AccountView.dataPtr x.src) (AccountView.dataPtr x.dst) a.data data
  payer : funds post x.g = funds w x.g
  parent : funds post x.src = funds w x.src
  dest : funds post x.dst = funds w x.dst

theorem saved {w post : SvmState} {x : Slots} {a : Raw} {data : Bytes} {n : Nat}
    (h : Space x n) (len : a.data.length = 34)
    (both : OwnerDual.Both w post (AccountView.dataPtr x.src) (AccountView.dataPtr x.dst) a.data data) :
    Saved w post x a data := by
  have payer := h.payer
  have owner := h.owner
  have parent := h.parent
  have dest := h.dest
  exact ⟨both,CreateIsoWrite.kept both (by omega) (.inr payer),
    CreateIsoWrite.kept both (by omega) (.inr owner),
    CreateIsoWrite.kept both dest (.inl (by rw [len];exact parent))⟩

def startBytes (b : UInt8) := encode 8 RegisterNode.tag.toNat ++ [7,b] ++ Creation.zeros 24

theorem written {s : SvmState} {p d msg : Ptr} {a : Raw} {b level : UInt8} {path : UInt64}
    (im : BytesAt s (AccountView.dataPtr d) (startBytes b))
    (src : BytesAt s (p+10) (field a 10 7)) (len : (field a 10 7).length = 7)
    (arg : BytesAt s (msg+8) (payload level path))
    (left : (p+10).toNat+7 ≤ (AccountView.dataPtr d).toNat)
    (tail : (AccountView.dataPtr d).toNat+34 ≤ (msg+8).toNat) :
    ∃ post, RegisterChild.save p d msg s = .ok () post ∧
      Updated s post (AccountView.dataPtr d) (RegisterChild.record a level path b) := by
  have n : (startBytes b).length = 34 := by simp [startBytes,width,Creation.zeros]
  have first : Filled s s (AccountView.dataPtr d) (startBytes b)
      (encode 8 RegisterNode.tag.toNat ++ [7,b]) := by
    refine ⟨by rw [n];simp [width],?_⟩
    rw [startBytes,List.drop_left]
    exact ⟨im,fun _ _ => rfl,rfl⟩
  obtain ⟨op,h⟩ := CreateMarginStore.append first src 10 7 (by simp [width]) len
    (by decide) (by rw [n];decide) (.inr (by rw [len];exact left))
  have size : (payload level path).length = 9 := by simp [payload,width]
  obtain ⟨last,k⟩ := CreateMarginStore.append h arg 17 9 (by simp [width,len]) size (by decide)
    (by rw [n];decide) (.inl (by rw [n];exact tail))
  have all := k.2
  have idx : (encode 8 RegisterNode.tag.toNat ++ [7,b] ++ field a 10 7 ++
      payload level path).length = 26 := by simp [width,len,size]
  have suffix : (startBytes b).drop 26 = Creation.zeros 8 := by rfl
  rw [idx,suffix] at all
  simp only [List.append_assoc] at all
  have eq : encode 8 RegisterNode.tag.toNat ++ ([7,b] ++ (field a 10 7 ++
      (payload level path ++ Creation.zeros 8))) = RegisterChild.record a level path b := by
    simp only [RegisterChild.record,List.append_assoc];rfl
  rw [eq] at all
  refine ⟨_,?_,all⟩
  simp only [RegisterChild.save,Bind.bind,SolanaM.bind,op,last]

structure Readback (w : SvmState) (x : Slots) (a : Raw) (level : UInt8) (path : UInt64) : Prop where
  space : Space x 34
  parent : BytesAt w (AccountView.dataPtr x.src) a.data
  terms : BytesAt w (x.msg+8) (payload level path)

theorem finish {w : SvmState} {x : Slots} {a : Raw} {level : UInt8} {path : UInt64}
    (h : Readback w x a level path) (len : a.data.length = 34)
    (zero : BytesAt w (AccountView.dataPtr x.dst) (Creation.zeros 34)) (b : UInt8) :
    let action := (child x).finish (RegisterNode.header w x.dst b)
    (¬ valid a level path → action = .err 6021 (RegisterNode.header w x.dst b)) ∧
    (valid a level path → ∃ post, action = .ok () post ∧
      Saved w post x (Registry.mark a path.toNat) (RegisterChild.record a level path b)) := by
  have left := h.space.parent
  have right := h.space.dest
  have tail := h.space.tail
  have limit := (AccountView.dataPtr x.dst).toNat_lt
  have top : (AccountView.dataPtr x.src+10).toNat = (AccountView.dataPtr x.src).toNat+10 :=
    u64_add_ofNat_toNat_noWrap (k := 10) (by omega)
  have height : (Creation.zeros 34).length = 34 := List.length_replicate
  have base := OwnerDual.start h.parent zero (by omega)
  have hdr := (CreateStore.init zero (by omega) RegisterNode.tag b).2
  have size : (encode 8 RegisterNode.tag.toNat ++ [7,b] ++ (Creation.zeros 34).drop 10).length = 34 :=
    by simp [width,height]
  have one := OwnerDual.rightStep base hdr (size.trans height.symm)
  have msg := CreateStore.preserved hdr h.terms (.inl (by rw [size];exact tail))
  have check := step one.left len msg
  simp only [child,RegisterChild.finish,RegisterNode.header,Bind.bind,SolanaM.bind,check]
  refine ⟨fun bad => ?_,fun good => ?_⟩
  · rw [ite_eq_right bad]
  rw [ite_eq_left good]
  obtain ⟨t,op,mark,_⟩ := RegisterProof.mark one.left len path
  have marked := (Registry.marked a path.toNat len).2.1
  have both := OwnerDual.leftStep one mark (marked.trans len.symm)
  have input := CreateStore.preserved mark msg (.inl (by omega))
  obtain ⟨src,n⟩ := RegisterWrite.slice both.left 10 7 (by omega) (by decide)
  rw [identity len] at src n
  have fresh : BytesAt t (AccountView.dataPtr x.dst) (startBytes b) := both.right
  obtain ⟨post,write,out⟩ := written (a := a) (p := AccountView.dataPtr x.src)
    fresh src n input (by omega) tail
  have final := OwnerDual.rightStep both out (by rw [size];simp [RegisterChild.record,n,payload,width,Creation.zeros])
  refine ⟨post,?_,saved h.space marked final⟩
  simp only [op,write]

end Program.RegisterChildWrite
