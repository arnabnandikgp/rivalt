import CreateIso

namespace Program.CreateIsoWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateBank CreateIsoParent CreateIso

/-! Starting at the post-allocation account images, the only two
modified data regions are the margin and the fresh isolated position.
The payer and destination lamport fields are outside both regions. -/

structure Readback (w : SvmState) (g ma m d pid msg : Ptr) (e : Env) (o a r : Raw)
    (sub : UInt16) : Prop where
  view : CreateIsoGuard.View w g ma m pid e o a r
  mid : BytesAt w (AccountView.dataPtr m+42) (field r 42 4)
  idLength : (field r 42 4).length = 4
  ix : BytesAt w (msg+8) (encode 2 sub.toNat)
  aboveId : w.stackSp.toNat ≤ (AccountView.dataPtr m+42).toNat
  aboveIx : w.stackSp.toNat ≤ (msg+8).toNat
  aboveG : w.stackSp.toNat ≤ (g+ABI.accLamportsOffset).toNat
  aboveD : w.stackSp.toNat ≤ (d+ABI.accLamportsOffset).toNat
  left : (g+ABI.accLamportsOffset).toNat + 8 ≤ (AccountView.dataPtr ma).toNat
  header : (AccountView.keyPtr ma).toNat + 32 ≤ (AccountView.dataPtr ma).toNat
  right : (AccountView.dataPtr ma).toNat + 1698 ≤ (d+ABI.accLamportsOffset).toNat
  beforeData : (d+ABI.accLamportsOffset).toNat + 8 ≤ (AccountView.dataPtr d).toNat
  idLeft : (AccountView.dataPtr ma).toNat + 1698 ≤ (AccountView.dataPtr m+42).toNat
  idRight : (AccountView.dataPtr m+42).toNat + 4 ≤ (AccountView.dataPtr d).toNat
  tail : (AccountView.dataPtr d).toNat + 157 ≤ (msg+8).toNat

theorem kept {s t : SvmState} {ma d q : Ptr} {xs ys : Bytes}
    (h : OwnerDual.Both s t ma d xs ys)
    (room : (q+ABI.accLamportsOffset).toNat+8 ≤ d.toNat)
    (apart : CreateMarginStore.Apart ma (q+ABI.accLamportsOffset) xs.length 8) :
    funds t q = funds s q := by
  let z := q+ABI.accLamportsOffset
  have im : BytesAt s z (encode 8 (s.readU64 z).toNat) := by
    have := d.toNat_lt
    refine ⟨?_,Output.word64 rfl⟩
    rw [width];unfold z;omega
  have post : BytesAt t z (encode 8 (s.readU64 z).toNat) := by
    refine ⟨im.fits,?_⟩
    intro j hj
    have := im.fits
    rw [width] at this
    have lt : j < 8 := by simpa only [width] using hj
    have pos : (z+UInt64.ofNat j).toNat = z.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
    unfold CreateMarginStore.Apart at apart
    have range : ma.toNat + xs.length ≤ z.toNat ∨ z.toNat + 8 ≤ ma.toNat := apart
    have endPos : z.toNat+8 ≤ d.toNat := room
    rw [h.frame _ (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)]
    exact im.data _ hj
  have eq := (AccountImage.tagEq post (by simp [width]) (s.readU64 z)).mpr
    (List.take_of_length_le (by simp [width]))
  exact congrArg UInt64.toNat eq

def Saved (w post : SvmState) (g ma d : Ptr) (par out : Raw) :=
  funds post g = funds w g ∧ funds post d = funds w d ∧
  ∃ t, GovernInput.Frame w t 192 ∧ OwnerDual.Both t post (AccountView.dataPtr ma)
    (AccountView.dataPtr d) par.data out.data

variable {w t : SvmState} {g ma m d pid msg : Ptr} {e : Env} {o a r : Raw} {sub : UInt16}

theorem write (h : Readback w g ma m d pid msg e o a r sub)
    (zero : BytesAt w (AccountView.dataPtr d) (Creation.zeros 157))
    (frame : GovernInput.Frame w t 192) (room : Wire.read a.data 99 2 + 1 < 65536)
    (rev : UInt64) (b : UInt8) (p : Raw) :
    let v := (counted t (AccountView.dataPtr ma)).writeU64 (AccountView.dataPtr ma+101) rev
    ∃ post, CreateIsoStore.save d (AccountView.keyPtr ma) msg (AccountView.dataPtr m+42) b v =
      .ok () post ∧ Saved w post g ma d (parent a rev) (initialized e a r p sub b) := by
  have below := GovernInput.below frame
  have left := h.left
  have header := h.header
  have right := h.right
  have before := h.beforeData
  have top := (AccountView.dataPtr d).toNat_lt
  have idL := h.idLeft
  have idR := h.idRight
  have tail := h.tail
  have view := h.view.parent.view
  have key := view.info.address
  have im := OwnerScratch.keepInput view.margin view.aboveM below
  have new := OwnerScratch.keepInput zero (by have := h.aboveD;omega) below
  have base := OwnerDual.start im new (by rw [view.size];omega)
  obtain ⟨updated,len⟩ := CreateIsoParent.written im view.size room rev
  have first := OwnerDual.leftStep base updated (len.trans view.size.symm)
  have dom := CreateStore.preserved updated (OwnerScratch.keepInput key.bytes key.above below)
    (.inr (by rw [width];exact header))
  have arg := CreateStore.preserved updated (OwnerScratch.keepInput h.ix h.aboveIx below)
    (.inl (by rw [len];omega))
  have id := CreateStore.preserved updated (OwnerScratch.keepInput h.mid h.aboveId below)
    (.inl (by rw [len];exact idL))
  obtain ⟨post,step,out⟩ := CreateIsoStore.written (x := a.account.key)
    first.right dom arg id h.idLength (.inr (by omega)) (.inl tail) (.inr idR) b
  have both := OwnerDual.rightStep first out (by
    simp [CreateIsoStore.record,asBytes,width,h.idLength,Creation.zeros])
  refine ⟨post,step,?_,?_,t,frame,both⟩
  · exact (kept (q := g) both (by omega) (.inr left)).trans
      (CreateGrantClock.balance below h.aboveG (by omega))
  · exact (kept (q := d) both before (.inl (by rw [len];exact right))).trans
      (CreateGrantClock.balance below h.aboveD (by omega))

theorem committed (h : Readback w g ma m d pid msg e o a r sub)
    (signer : o.signer) (zero : BytesAt w (AccountView.dataPtr d) (Creation.zeros 157))
    (p : Raw) {post : SvmState} {b : UInt8} (ok : complete g ma m d pid msg b w = .ok () post) :
    ∃ rev, Conditions e o a r rev ∧ Saved w post g ma d (parent a rev) (initialized e a r p sub b) := by
  rw [complete,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨t,auth,rest⟩ := ok
  have checks := CreateIsoGuard.checked h.view signer
  have frame := checks.frame t auth
  have view := h.view.parent.view
  have im := OwnerScratch.keepInput view.margin view.aboveM (GovernInput.below frame)
  simp only [Bind.bind,SolanaM.bind,result im view.size] at rest
  by_cases room : Wire.read a.data 99 2 + 1 < 65536
  · rw [ite_eq_left room] at rest
    cases next : Transfer.next (word a 101) with
    | none => rw [next] at rest;contradiction
    | some rev =>
      rw [next] at rest
      obtain ⟨z,call,done⟩ := write h zero frame room rev b p
      simp only [call] at rest
      cases rest
      exact ⟨rev,⟨checks.iff.mp ⟨_,auth⟩,room,next⟩,done⟩
  · rw [ite_eq_right room] at rest
    contradiction

theorem accepted (h : Readback w g ma m d pid msg e o a r sub)
    (signer : o.signer) (zero : BytesAt w (AccountView.dataPtr d) (Creation.zeros 157))
    (p : Raw) (b : UInt8) {rev : UInt64} (good : Conditions e o a r rev) :
    ∃ post, complete g ma m d pid msg b w = .ok () post := by
  have checks := CreateIsoGuard.checked h.view signer
  obtain ⟨t,auth⟩ := checks.iff.mpr good.1
  have frame := checks.frame t auth
  have view := h.view.parent.view
  have im := OwnerScratch.keepInput view.margin view.aboveM (GovernInput.below frame)
  obtain ⟨z,call,_⟩ := write h zero frame good.2.1 rev b p
  refine ⟨z,?_⟩
  simp only [complete,Bind.bind,SolanaM.bind,auth,result im view.size,ite_eq_left good.2.1,good.2.2,call]

end Program.CreateIsoWrite
