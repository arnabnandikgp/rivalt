import BankAttachOrder

namespace Program.BankAttachShape
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTriple OwnerAdmission BankAttachOrder BankTrace
variable {a b d : SerializedAccSpec} {r : Runtime}

theorem shift (base n market pos i : Ptr) : Silent (Owner.shift base n market pos i) := by
  unfold Owner.shift
  split
  · exact fun _ => rfl
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  split
  · exact fun _ => rfl
  apply BankTrace.bind (BankQuiet.copy _ _ _)
  exact fun _ _ => rfl

theorem scan (base n market pos : Ptr) (k : Nat) :
    Silent (OwnerScan.scan base n market k pos) := by
  induction k generalizing pos with
  | zero => exact fun _ => rfl
  | succ k ih =>
    rw [OwnerScan.scan]
    apply BankTrace.bind (shift _ _ _ _ _)
    exact ih

theorem silent (m a id : Ptr) : Silent (Owner.attach m a id) := by
  rw [OwnerScan.attachEq,OwnerIndex.prepareEq]
  apply BankTrace.bind
  · apply BankTrace.bind (BankWireThree.market _ _ _)
    intro _ state
    rw [OwnerIndex.inputs]
    dsimp only
    split
    · split
      · split <;> rfl
      rfl
    rfl
  rintro ⟨base,n,market⟩
  apply BankTrace.bind (scan _ _ _ _ _)
  exact fun pos state => finalWrites state m base n market pos

theorem trace {xs : List SerializedAccSpec} (wire : ValidSerializedInput s p xs len)
    (size : 8 ≤ len) (op : (message s p xs len).take 8 = tag) (count : xs.length = 3) :
    observed (OwnerWire.entry p s) = traceOf s := by
  rw [route wire size op (by omega)]
  have quiet : Silent (BankAttachOrder.run p len xs) := by
    simp only [BankAttachOrder.run,count,show ¬(3:Nat) > 3 by decide,ite_false]
    apply BankTrace.bind (BankTrace.original _ _)
    intro
    apply BankTrace.bind (BankTrace.signature _ _)
    intro
    apply BankTrace.bind (BankChecks.margin _ _ _ _)
    intro
    apply BankTrace.bind (silent _ _ _)
    exact fun _ _ => rfl
  exact quiet s

theorem headers (h : BankChildShape.Context s p a b d len r)
    (size : 8 ≤ len) (op : (message s p [a,b,d] len).take 8 = tag)
    (ok : OwnerWire.entry p s = .ok () t) :
    BankTriple.Input s p a b d len r ∧ d.dataLen.toNat = 83 ∧
      a.isSigner ≠ 0 ∧ b.isWritable ≠ 0 := by
  have entry := ok
  rw [BankWireMany.forwarded h.wire size (.inr (.inl op)) rfl] at entry
  obtain ⟨marker,signed⟩ := OwnerEntry.ownerSigned h.wire rfl _ entry
  rw [route h.wire size op (by simp)] at ok
  simp only [BankAttachOrder.run,List.length_cons,List.length_nil,Nat.reduceAdd,show ¬(3:Nat) > 3 by decide,ite_false] at ok
  obtain ⟨⟨⟩,s₁,one,r₁⟩ := (bind_ok_iff ..).mp ok
  have orig := ((requireNonDup_ok_iff ..).mp one).2
  subst s₁
  obtain ⟨⟨⟩,s₂,sig,r₂⟩ := (bind_ok_iff ..).mp r₁
  have seen := ((requireSigner_ok_iff ..).mp sig).2
  subst s₂
  obtain ⟨⟨⟩,_,ma,r₃⟩ := (bind_ok_iff ..).mp r₂
  obtain ⟨⟨⟩,_,att,_⟩ := (bind_ok_iff ..).mp r₃
  rw [OwnerScan.attachEq,OwnerIndex.prepareEq] at att
  obtain ⟨_,_,prep,_⟩ := (bind_ok_iff ..).mp att
  obtain ⟨⟨⟩,_,ctx,_⟩ := (bind_ok_iff ..).mp prep
  obtain ⟨⟨mark,_,width,_⟩,_⟩ := (OwnerContext.contextCheck ..).mp ctx
  obtain ⟨input,sz,w⟩ := BankChildShape.base h ma mark width marker
  have sa : ValidAccSlot s (accPtr p [a,b,d] 0) a := h.wire.slotsValid 0 (by simp)
  rw [ValidAccSlot,ite_eq_right (by simp [input.one])] at sa
  exact ⟨input,sz,fun z => signed (sa.2.1.trans z),w⟩

end Program.BankAttachShape
