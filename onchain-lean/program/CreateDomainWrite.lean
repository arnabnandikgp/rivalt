import CreateDomainRoute
import CreateIsoWrite

namespace Program.CreateDomainWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateBank CreateDomainStore CreateDomainFlow CreateDomainRoute

/-! The last System call must preserve the earlier token account.
The writes after that call touch only the domain and cash data. -/

structure Readback (z : SvmState) (x : Slots) (m d p : Raw) (id : UInt16) : Prop where
  mint : BytesAt z (AccountView.dataPtr x.mint) m.data
  args : BytesAt z (x.msg+8) (encode 2 id.toNat)
  mintKey : BytesAt z (AccountView.keyPtr x.mint) (asBytes m.account.key)
  domKey : BytesAt z (AccountView.keyPtr x.d) (asBytes d.account.key)
  vaultKey : BytesAt z (AccountView.keyPtr x.v) (asBytes p.account.key)
  payer : (x.g+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr x.d).toNat
  mintEnd : (AccountView.keyPtr x.mint).toNat+32 ≤ (AccountView.dataPtr x.d).toNat
  dk : (AccountView.keyPtr x.d).toNat+32 ≤ (AccountView.dataPtr x.d).toNat
  first : (x.d+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr x.d).toNat
  keyStart : (AccountView.dataPtr x.d).toNat+82 ≤ (AccountView.keyPtr x.v).toNat
  keyEnd : (AccountView.keyPtr x.v).toNat+32 ≤ (x.v+ABI.accLamportsOffset).toNat
  second : (x.v+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr x.v).toNat
  middle : (AccountView.dataPtr x.v).toNat+165 ≤ (x.l+ABI.accLamportsOffset).toNat
  third : (x.l+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr x.l).toNat

structure Kept (u w z : SvmState) (x : Slots) : Prop where
  domain : funds z x.d = funds u x.d
  vault : funds z x.v = funds w x.v
  before : ∀ bs : Bytes, bs.length = 82 → BytesAt u (AccountView.dataPtr x.d) bs →
    BytesAt z (AccountView.dataPtr x.d) bs
  between : ∀ bs : Bytes, bs.length = 165 → BytesAt w (AccountView.dataPtr x.v) bs →
    BytesAt z (AccountView.dataPtr x.v) bs

structure Saved (z post : SvmState) (x : Slots) (dc vc lc : Bytes) : Prop where
  writes : OwnerDual.Both z post (AccountView.dataPtr x.d) (AccountView.dataPtr x.l) dc lc
  token : BytesAt post (AccountView.dataPtr x.v) vc
  payer : funds post x.g = funds z x.g
  domain : funds post x.d = funds z x.d
  vault : funds post x.v = funds z x.v
  ledger : funds post x.l = funds z x.l

variable {s u v w z : SvmState} {x : Slots} {e : Env} {o m d a p : Raw} {id : UInt16} {vb : UInt8}

theorem finish (h : Readback z x m d p id) (len : m.data.length = 82)
    (k : Kept u w z x) (paid : Allocations s u v w z x e o m a vb) (db ab lb : UInt8) :
    let action := complete x db ab vb lb z
    (¬ CreateDomainGate.allowed m → action = .err 6003 z) ∧
    (CreateDomainGate.allowed m → id ≠ 0 → action = .err 6002 z) ∧
    (CreateDomainGate.allowed m → id = 0 → ∃ post, action = .ok () post ∧
      Saved z post x (config m.account.key p.account.key db vb ab)
        (CreateDomainHost.physical m.account.key a.account.key) (cash d.account.key lb)) := by
  simp only [complete,Bind.bind,SolanaM.bind,CreateDomainGate.step h.mint len h.args]
  refine ⟨fun bad => ?_,fun good bad => ?_,fun good valid => ?_⟩
  · rw [ite_eq_right bad]
  · rw [ite_eq_left good,ite_eq_right bad]
  rw [ite_eq_left good,ite_eq_left valid]
  have left := h.payer
  have key := h.dk
  have first := h.first
  have start := h.keyStart
  have endKey := h.keyEnd
  have second := h.second
  have middle := h.middle
  have third := h.third
  have zero : BytesAt z (AccountView.dataPtr x.d) (Creation.zeros 82) :=
    k.before _ List.length_replicate paid.domain.zero
  have blank : BytesAt z (AccountView.dataPtr x.l) (Creation.zeros 76) := paid.ledger.zero
  have size : (CreateDomainHost.physical m.account.key a.account.key).length = 165 := by
    simp [CreateDomainHost.physical,asBytes,width,Creation.zeros]
  have token := k.between _ size paid.image.data
  have base := OwnerDual.start zero blank (by rw [Creation.zeros,List.length_replicate];omega)
  obtain ⟨t,op,out⟩ := configWrite zero h.mintKey h.vaultKey (.inr h.mintEnd) (.inl start) db vb ab
  have widthD : (config m.account.key p.account.key db vb ab).length = 82 := by
    simp [config,asBytes,width,Creation.zeros]
  have one := OwnerDual.leftStep base out (by rw [widthD,Creation.zeros,List.length_replicate])
  have dom := CreateStore.preserved out h.domKey (.inr (by rw [asBytes,width];exact key))
  have im := CreateStore.preserved out token (.inl (by omega))
  obtain ⟨post,op2,last⟩ := ledgerWrite one.right dom (.inr (by omega)) lb
  have both := OwnerDual.rightStep one last (by simp [cash,asBytes,width,Creation.zeros])
  refine ⟨post,?_,both,CreateStore.preserved last im (.inr (by omega)),?_,?_,?_,?_⟩
  · simp only [op,op2]
  · exact CreateIsoWrite.kept both (by omega) (.inr left)
  · exact CreateIsoWrite.kept both (by omega) (.inr first)
  · exact CreateIsoWrite.kept both (by omega) (.inl (by omega))
  · exact CreateIsoWrite.kept both third (.inl (by omega))

end Program.CreateDomainWrite
