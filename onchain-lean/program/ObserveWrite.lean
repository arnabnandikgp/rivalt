import ObserveProject

namespace Program.ObserveWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateMarginStore ObserveProject

/-! A fixed-length image tracks each write and the frame around it.
The same helpers apply to the variable offset in the funding account. -/

structure Block (n : Nat) (s t : SvmState) (p : Ptr) (xs : Bytes) : Prop where
  full : xs.length = n
  out : Updated s t p xs

variable {s t u : SvmState} {n : Nat} {p q : Ptr} {xs ys : Bytes}

theorem Block.keep (b : Block n s t p xs) (input : BytesAt s q ys)
    (sep : Apart p q n ys.length) : BytesAt t q ys :=
  CreateStore.preserved b.out input (by rw [b.full];exact sep)

theorem Block.step (b : Block n s t p xs) (i : Nat) (room : i+ys.length ≤ n)
    (h : Updated t u p (Wire.put xs i ys)) : Block n s u p (Wire.put xs i ys) := by
  have size := (overwrite xs ys i (by rw [b.full];exact room)).1
  exact ⟨size.trans b.full,compose b.out h size.symm⟩

theorem Block.copy (b : Block n s t p xs) (input : BytesAt s q ys)
    (i : Nat) (count : Ptr) (len : ys.length = count.toNat) (pos : 0 < count.toNat)
    (room : i+count.toNat ≤ n) (sep : Apart p q n ys.length) :
    memcpy (p+UInt64.ofNat i) q count t = .ok () (OwnerBytes.afterCopy t (p+UInt64.ofNat i) q count) ∧
    Block n s (OwnerBytes.afterCopy t (p+UInt64.ofNat i) q count) p (Wire.put xs i ys) := by
  obtain ⟨op,h⟩ := CreateStore.copy b.out.data (b.keep input sep) i count len pos
    (by rw [b.full];exact room) (by rw [b.full];exact sep)
  exact ⟨op,b.step i (by rw [len];exact room) h⟩

theorem Block.word (b : Block n s t p xs) (input : BytesAt s q ys)
    (len : ys.length = 8) (i : Nat) (room : i+8 ≤ n) (sep : Apart p q n 8) :
    Block n s (t.writeU64 (p+UInt64.ofNat i) (t.readU64 q)) p (Wire.put xs i ys) :=
  b.step i (by rw [len];exact room) (ObserveRiskWrite.copy64 b.out.data
    (b.keep input (by rw [len];exact sep)) len i (by rw [b.full];exact room))

structure Layout (mp sp ap feed : Ptr) : Prop where
  market : mp.toNat+83 ≤ ap.toNat
  state : sp.toNat+51 ≤ ap.toNat
  key : ap.toNat+243 ≤ (AccountView.keyPtr feed).toNat
  data : ap.toNat+243 ≤ (AccountView.dataPtr feed).toNat

theorem afterPtr {p q : Ptr} {xs : Bytes} (im : BytesAt s q xs) (a : p.toNat+n ≤ q.toNat)
    (i m : Nat) (fits : i+m ≤ xs.length) (pos : 0 < m) : Apart p (q+UInt64.ofNat i) n m := by
  have h := im.fits
  left
  rw [u64_add_ofNat_toNat_noWrap (by omega)]
  omega

theorem beforePtr {p q : Ptr} {xs : Bytes} (im : BytesAt s q xs)
    (a : q.toNat+xs.length ≤ p.toNat) (i m : Nat) (fits : i+m ≤ xs.length) (pos : 0 < m) :
    Apart p (q+UInt64.ofNat i) n m := by
  have h := im.fits
  right
  rw [u64_add_ofNat_toNat_noWrap (by omega)]
  omega

theorem saveImage {mp sp ap feed clock : Ptr} {m st a f : Raw} {c : RiskWire.Clock}
    (h : ObserveApprove.Inputs s mp sp ap feed clock m st a f c)
    (input : BytesAt s (AccountView.keyPtr feed) (asBytes f.account.key))
    (layout : Layout mp sp ap feed) (seq : UInt64) :
    ∃ post, save mp sp ap feed (s.writeU64 (ap+230) seq) = .ok () post ∧
      Block 243 s post ap (Observation.projected a m st f seq).data ∧ post.stackSp = s.stackSp := by
  have size : 230+8 ≤ a.data.length := by rw [h.sz];decide
  have start : Block 243 s (s.writeU64 (ap+230) seq) ap (write64 a.data 230 seq) :=
    ⟨(length64 _ _ seq size).trans h.sz,StoreImage.word h.snap 230 seq size⟩
  have lk : (asBytes f.account.key).length = 32 := width ..
  obtain ⟨cp1,b1⟩ := start.copy input 79 32 lk (by decide) (by decide) (.inl layout.key)
  obtain ⟨num,ln⟩ := RegisterWrite.slice h.oracle 46 8 (by rw [h.fs];decide) (by decide)
  have b2 := b1.word num ln 111 (by decide)
    (afterPtr h.oracle layout.data 46 8 (by rw [h.fs];decide) (by decide))
  rw [adjacent _ _ _ _ _ (by rw [lk]) (by rw [start.full];decide)] at b2
  obtain ⟨time,lt⟩ := RegisterWrite.slice h.oracle 86 16 (by rw [h.fs];decide) (by decide)
  obtain ⟨cp2,b3⟩ := b2.copy time 119 16 lt (by decide) (by decide)
    (by rw [lt];exact afterPtr h.oracle layout.data 86 16 (by rw [h.fs];decide) (by decide))
  rw [adjacent _ _ _ _ _ (by rw [List.length_append,lk,ln]) (by rw [start.full];decide)] at b3
  obtain ⟨price,lp⟩ := RegisterWrite.slice h.oracle 54 32 (by rw [h.fs];decide) (by decide)
  obtain ⟨cp3,b4⟩ := b3.copy price 135 32 lp (by decide) (by decide)
    (by rw [lp];exact afterPtr h.oracle layout.data 54 32 (by rw [h.fs];decide) (by decide))
  rw [adjacent _ _ _ _ _ (by simp [lk,ln,lt]) (by rw [start.full];decide)] at b4
  obtain ⟨rev,lr⟩ := RegisterWrite.slice h.state 42 8 (by rw [h.ss];decide) (by decide)
  have b5 := b4.word rev lr 169 (by decide) (beforePtr h.state (by rw [h.ss];exact layout.state)
    42 8 (by rw [h.ss];decide) (by decide))
  obtain ⟨rate,ls⟩ := RegisterWrite.slice h.market 79 4 (by rw [h.ms];decide) (by decide)
  have src := b5.keep rate (by rw [ls];exact beforePtr h.market (by rw [h.ms];exact layout.market) 79 4 (by rw [h.ms];decide) (by decide))
  have b6 := b5.step 177 (by rw [ls];decide)
    (CreateGrantStore.copyId b5.out.data src ls 177 (by rw [b5.full];decide))
  rw [adjacent _ _ _ _ _ (by rw [lr]) (by rw [b4.full];decide)] at b6
  rw [← project h.ms h.ss h.fs h.sz]
  refine ⟨_,?_,b6,rfl⟩
  simp only [show UInt64.ofNat 79 = 79 by rfl,
    show UInt64.ofNat 111 = 111 by rfl,
    show UInt64.ofNat 46 = 46 by rfl,
    show UInt64.ofNat 119 = 119 by rfl,
    show UInt64.ofNat 86 = 86 by rfl,
    show UInt64.ofNat 135 = 135 by rfl,
    show UInt64.ofNat 54 = 54 by rfl] at cp1 cp2 cp3
  simp only [ObserveProject.save,Bind.bind,SolanaM.bind,cp1,cp2,cp3,storeU64,rawStoreU64,loadU64,rawLoadU64]
  rfl

end Program.ObserveWrite
