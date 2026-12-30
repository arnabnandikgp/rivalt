import CreateList
import CreateSettle

namespace Program.CreateListWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateBank CreateListGate CreateListStore

/-! Three disjoint data writes follow the two account allocations.
After both calls the market must still have its initial zero image.
The balance of that account is related to the first call separately. -/

structure Readback (w : SvmState) (g dom m st msg : Ptr) (d a : Raw) (id : UInt32)
    (cross : UInt8) : Prop where
  domain : BytesAt w (AccountView.dataPtr dom) d.data
  size : d.data.length = 82
  market : BytesAt w (AccountView.dataPtr m) (Creation.zeros 83)
  domainKey : BytesAt w (AccountView.keyPtr dom) (asBytes d.account.key)
  marketKey : BytesAt w (AccountView.keyPtr m) (asBytes a.account.key)
  terms : BytesAt w (msg+8) (payload id cross)
  payer : (g+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr dom).toNat
  dk : (AccountView.keyPtr dom).toNat+32 ≤ (AccountView.dataPtr dom).toNat
  marketStart : (AccountView.dataPtr dom).toNat+82 ≤ (AccountView.keyPtr m).toNat
  keyEnd : (AccountView.keyPtr m).toNat+32 ≤ (m+ABI.accLamportsOffset).toNat
  first : (m+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr m).toNat
  second : (AccountView.dataPtr m).toNat+83 ≤ (st+ABI.accLamportsOffset).toNat
  third : (st+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr st).toNat
  tail : (AccountView.dataPtr st).toNat+51 ≤ (msg+8).toNat

theorem afterLeft {s t : SvmState} {p : Ptr} {xs : Bytes} (h : Updated s t p xs)
    (q : Ptr) (after : p.toNat+xs.length ≤ (q+ABI.accLamportsOffset).toNat)
    (fits : (q+ABI.accLamportsOffset).toNat+8 ≤ 2^64) :
    funds t q = funds s q := by
  let a := q+ABI.accLamportsOffset
  have im : BytesAt s a (encode 8 (s.readU64 a).toNat) :=
    ⟨by rw [width];exact fits,Output.word64 rfl⟩
  have kept := CreateStore.preserved h im (.inl after)
  have eq := (AccountImage.tagEq kept (by simp [width]) (s.readU64 a)).mpr
    (List.take_of_length_le (by simp [width]))
  exact congrArg UInt64.toNat eq

structure Saved (w post : SvmState) (g dom m st : Ptr) (x y z : Bytes) : Prop where
  domain : BytesAt post (AccountView.dataPtr dom) x
  market : BytesAt post (AccountView.dataPtr m) y
  state : BytesAt post (AccountView.dataPtr st) z
  quiet : OwnerEvents.traceOf post = OwnerEvents.traceOf w
  payer : funds post g = funds w g
  first : funds post m = funds w m
  second : funds post st = funds w st
  outside : ∀ q, ¬ inSpanNat (AccountView.dataPtr dom) x.length q →
    ¬ inSpanNat (AccountView.dataPtr m) y.length q →
    ¬ inSpanNat (AccountView.dataPtr st) z.length q → post.mem q = w.mem q

variable {w : SvmState} {g dom m st msg : Ptr} {d a : Raw} {id : UInt32} {cross : UInt8}

theorem saved {u v post : SvmState} {x y z : Bytes} (h : Readback w g dom m st msg d a id cross)
    (one : Updated w u (AccountView.dataPtr dom) x)
    (two : Updated u v (AccountView.dataPtr m) y)
    (three : Updated v post (AccountView.dataPtr st) z)
    (lx : x.length = 82) (ly : y.length = 83) :
    Saved w post g dom m st x y z := by
  have left := h.payer
  have mk := h.marketStart
  have keyEnd := h.keyEnd
  have first := h.first
  have second := h.second
  have third := h.third
  have top := (AccountView.dataPtr st).toNat_lt
  have d := CreateStore.preserved two one.data (.inr (by omega))
  refine ⟨CreateStore.preserved three d (.inr (by omega)),
    CreateStore.preserved three two.data (.inr (by omega)),three.data,
    three.quiet.trans (two.quiet.trans one.quiet),?_,?_,?_,?_⟩
  · rw [CreateSettle.unchanged three g (by omega),CreateSettle.unchanged two g (by omega),
      CreateSettle.unchanged one g left]
  · rw [CreateSettle.unchanged three m (by omega),CreateSettle.unchanged two m first,
      afterLeft one m (by omega) (by omega)]
  · rw [CreateSettle.unchanged three st third,afterLeft two st (by omega) (by omega),
      afterLeft one st (by omega) (by omega)]
  · intro q l mid r
    exact (three.frame q r).trans ((two.frame q mid).trans (one.frame q l))

theorem finish (h : Readback w g dom m st msg d a id cross)
    (zero : BytesAt w (AccountView.dataPtr st) (Creation.zeros 51)) (mb sb : UInt8) :
    let action := CreateList.complete dom m st msg mb sb w
    (¬ valid d id cross → action = .err 6007 w) ∧
    (valid d id cross → ¬ id.toNat + 1 < 2^32 → action = .err 6010 w) ∧
    (valid d id cross → id.toNat + 1 < 2^32 → ∃ post, action = .ok () post ∧
      Saved w post g dom m st (change d id).data (marketData d.account.key id cross mb)
        (stateData a.account.key sb)) := by
  simp only [CreateList.complete,Bind.bind,SolanaM.bind,CreateListGate.step h.domain h.size h.terms]
  refine ⟨fun bad => ?_,fun good bad => ?_,fun good fits => ?_⟩
  · rw [ite_eq_right bad]
  · rw [ite_eq_left good,ite_eq_right bad]
  rw [ite_eq_left good,ite_eq_left fits]
  have dk := h.dk
  have mk := h.marketStart
  have keyEnd := h.keyEnd
  have first := h.first
  have second := h.second
  have third := h.third
  have tail := h.tail
  obtain ⟨one,lx,_⟩ := CreateListGate.written h.domain h.size fits
  have market := CreateStore.preserved one h.market (.inl (by omega))
  have domKey := CreateStore.preserved one h.domainKey (.inr (by rw [asBytes,width];exact dk))
  have data := CreateStore.preserved one h.terms (.inl (by omega))
  obtain ⟨v,step,two⟩ := marketWrite market domKey data (.inr (by omega)) (.inl (by omega)) mb
  have ly : (marketData d.account.key id cross mb).length = 83 := by
    simp [marketData,asBytes,Creation.zeros,width]
  have state := CreateStore.preserved two (CreateStore.preserved one zero (.inl (by omega)))
    (.inl (by omega))
  have mkData := CreateStore.preserved two (CreateStore.preserved one h.marketKey (.inl (by omega)))
    (.inr (by rw [asBytes,width];omega))
  obtain ⟨post,last,three⟩ := stateWrite state mkData (.inr (by omega)) sb
  refine ⟨post,?_,saved h one two three lx ly⟩
  simp only [step,last]

end Program.CreateListWrite
