import BankActivate

namespace Program.BankActivePost
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority BankServices
variable {s t u v : SvmState} {p len q : Ptr} {xs ys : List SerializedAccSpec}
    {e env : Governance.Env} {x : ActivateAdmission.Slots} {r : ActivateAdmission.Rows} {ix : Bytes}
open BankTable BankRetain BankRegion GovernRoute

def rows (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : ActivateAdmission.Rows :=
  let get := row s p xs
  ⟨get 0,get 1,get 2,get 3,get 4,get 5,get 6,get 7,get 8,get 9,get 10,get 11,get 12,get 13⟩

def writes (i : Nat) := i = 4 ∨ i = 5

theorem atRow {i : Nat} {bs : Bytes} (im : BytesAt t (data p xs i) bs)
    (width : bs.length = (descriptor xs i).dataLen.toNat) :
    (row t p xs i).data = bs := by
  change bytes t _ (descriptor xs i).dataLen.toNat = bs
  rw [← width]
  exact readback _ _ _ im

/-! Read both writes from the post-state, using the original descriptors.
The frame includes the other twelve accounts and every header. -/
theorem committed (tab : Table s p xs len)
    (h : ActivateInput.Linked s p xs len (ActivateRoute.slots p xs len) e (rows s p xs) (message s p xs len))
    (ok : Activate.entry p s = .ok () t) :
    Preserved s t p xs len writes ∧ traceOf t = traceOf s ∧
    ∃ n seq : UInt64, n.toNat = (word (row s p xs 4) 42).toNat+1 ∧
      seq.toNat = (word (row s p xs 5) 230).toNat+1 ∧
      (row t p xs 4).data = (ActivateWrite.state (row s p xs 4) n).data ∧
      (row t p xs 5).data = (ActivateWrite.risk (row s p xs 5) n seq).data := by
  obtain ⟨_,_,_,out,n,seq,one,two,rfl,rfl⟩ := ActivateEntry.committed h ok
  have rev := ((BankActivate.decision h).mp ⟨_,ok⟩).2.2.1
  rw [← rev] at one
  have ss : (row s p xs 4).data.length = 51 := h.ss
  have sz : (row s p xs 5).data.length = 243 := h.sz
  have sw := BankTable.size.symm.trans ss
  have aw := BankTable.size.symm.trans sz
  have hi := h.size
  refine ⟨preserve tab ?_,out.quiet,n,seq,one,two,atRow out.state ?_,atRow out.risk ?_⟩
  · intro k lo unchanged
    apply out.frame k lo
    · have f := unchanged 4 (by omega) (.inl rfl)
      rw [sw] at f
      exact f
    · have f := unchanged 5 (by omega) (.inr rfl)
      rw [aw] at f
      exact f
  · have size := (overwrite (row s p xs 4).data (encode 8 n.toNat ++ [2]) 42
      (by simp [width,ss])).1
    exact size.trans BankTable.size
  · have size := length64 (row s p xs 5).data 169 n (by omega)
    exact (length64 _ 230 seq (by omega)).trans (size.trans BankTable.size)

theorem risk (a : Raw) (sz : a.data.length = 243) (n seq : UInt64) :
    let b := ActivateWrite.risk a n seq
    word b 169 = n ∧ word b 230 = seq ∧
    ∀ i len, (i+len ≤ 169 ∨ 177 ≤ i) → (i+len ≤ 230 ∨ 238 ≤ i) →
      field b i len = field a i len := by
  have lim : 169+8 ≤ a.data.length := by omega
  have size := length64 a.data 169 n lim
  have room : 230+8 ≤ (write64 a.data 169 n).length := by omega
  simp only [ActivateWrite.risk,word,disjoint64 _ _ seq room 169 8 (by decide),
    read_write64 _ _ seq room,read_write64 _ _ n lim,UInt64.ofNat_toNat,true_and]
  intro i len left right
  unfold field write64
  rw [ObserveProject.outside _ _ _ _ (by rw [width];exact room) (by rw [width];exact right),
      ObserveProject.outside _ _ _ _ (by rw [width];exact lim) (by rw [width];exact left)]

theorem counters (tab : Table s p xs len)
    (h : ActivateInput.Linked s p xs len (ActivateRoute.slots p xs len) e (rows s p xs) (message s p xs len))
    (ok : Activate.entry p s = .ok () t) :
    let st := row t p xs 4
    let a := row t p xs 5
    (word st 42).toNat = (word (row s p xs 4) 42).toNat+1 ∧ byte st 50 = 2 ∧
    st.data.take 42 = (row s p xs 4).data.take 42 ∧ word a 169 = word st 42 ∧
    (word a 230).toNat = (word (row s p xs 5) 230).toNat+1 ∧
    ∀ i len, (i+len ≤ 169 ∨ 177 ≤ i) → (i+len ≤ 230 ∨ 238 ≤ i) →
      field a i len = field (row s p xs 5) i len := by
  obtain ⟨_,_,n,seq,one,two,left,right⟩ := committed tab h ok
  have st := BankMarketFields.statusBytes (row s p xs 4) h.ss 2 n
  have a := risk (row s p xs 5) h.sz n seq
  dsimp only
  simp only [word,byte,field,left,right]
  exact ⟨(congrArg UInt64.toNat st.1).trans one,st.2.1,st.2.2,a.1.trans st.1.symm,
    (congrArg UInt64.toNat a.2.1).trans two,a.2.2⟩

end Program.BankActivePost
