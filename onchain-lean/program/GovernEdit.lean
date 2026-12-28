import GovernGate

namespace Program.GovernEdit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents
open OwnerAdmission (Meta storedAfter metaAfter)
open GovernInput
open GovernRoute GovernGate
open OwnerPair (message program)

/-! Two market instructions have disjoint serialized lengths. Read
their fields from the original image and check the exact write set. -/

theorem decodeByte {s : SvmState} {ix : Ptr} {xs : Bytes} (im : BytesAt s ix xs)
    (i : Nat) (room : i < xs.length) :
    s.readU8 (ix+UInt64.ofNat i) = UInt8.ofNat (read xs i 1) := by
  have one : (xs.drop i).take 1 = [xs[i]] := by
    apply List.ext_getElem (by simp;omega)
    intro j hj h
    have zero : j = 0 := by simp at h;omega
    subst j
    rw [List.getElem_take,List.getElem_drop]
    rfl
  rw [Wire.read,one,SvmState.readU8,im.data _ room]
  simp [decode]

theorem adjacent (xs a b : Bytes) (i : Nat) (room : i+a.length+b.length ≤ xs.length) :
    put (put xs i a) (i+a.length) b = put xs i (a++b) := by
  have len : (xs.take i ++ a).length = i+a.length := by
    rw [List.length_append,List.length_take];omega
  have head : (put xs i a).take (i+a.length) = xs.take i ++ a := by
    unfold put
    have take := List.take_left (l₁ := xs.take i ++ a) (l₂ := xs.drop (i+a.length))
    rw [len] at take
    exact take
  have rest := (overwrite xs a i (by omega)).2.2.2
  change (put xs i a).take _ ++ b ++ (put xs i a).drop _ = _
  rw [head,← List.drop_drop,rest,List.drop_drop]
  simp only [put,List.append_assoc,List.length_append,Nat.add_assoc]

theorem statusWrite {s : SvmState} {st : Ptr} {xs : Bytes}
    (im : BytesAt s st xs) (len : xs.length = 51) (status : UInt8) (rev : UInt64) :
    StoreImage.Updated s ((s.writeU8 (st+50) status).writeU64 (st+42) rev) st
      (put xs 42 (encode 8 rev.toNat ++ [status])) := by
  have fit : 50 + ([status] : Bytes).length ≤ xs.length := by simp [len]
  have flag := StoreImage.byte im 50 status (by omega)
  have size := (overwrite xs _ _ fit).1
  have seq := StoreImage.word flag.data 42 rev (by omega)
  have both := StoreImage.compose flag seq (length64 _ _ _ (by omega)).symm
  have eq := adjacent xs (encode 8 rev.toNat) [status] 42 (by simp [len,width])
  rw [width] at eq
  rw [← eq,OwnerDual.reversePut _ _ _ _ _ (by rw [width];decide) fit]
  exact both

theorem layout {s : SvmState} {m st ix : Ptr} {xs : Bytes}
    (input : BytesAt s ix xs) (len : xs.length = 52)
    (sep : m.toNat+83 ≤ st.toNat) (last : st.toNat+51 ≤ ix.toNat) :
    GovernCopy.Layout m st ix := by
  have room := input.fits
  have a : (ix+16).toNat = ix.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have b : (m+47).toNat = m.toNat+47 := u64_add_ofNat_toNat_noWrap (k := 47) (by omega)
  have c : (st+42).toNat = st.toNat+42 := u64_add_ofNat_toNat_noWrap (k := 42) (by omega)
  exact ⟨by omega,by omega,by omega,.inr (by omega),.inl (by omega)⟩

abbrev feed (xs : Bytes) := BitVec.ofNat 256 (read xs 16 32)
abbrev config (xs : Bytes) :=
  asBytes (feed xs) ++ encode 2 (read xs 48 2) ++ encode 2 (read xs 50 2)

theorem configBytes (xs : Bytes) (size : xs.length = 52) :
    config xs = (xs.drop 16).take 36 := by
  have encoded (i k : Nat) (room : i+k ≤ xs.length) :
      encode k (read xs i k) = (xs.drop i).take k := by
    have len : ((xs.drop i).take k).length = k := by simp only [List.length_take,List.length_drop];omega
    have eq := (Output.recover ((xs.drop i).take k)).2
    rw [len] at eq
    exact eq
  have bound := OwnerDelegate.readBound xs 16 32
  rw [config,asBytes,feed,BitVec.toNat_ofNat,Nat.mod_eq_of_lt bound,encoded 16 32 (by omega),
    encoded 48 2 (by omega),encoded 50 2 (by omega),List.append_assoc,
    show 36 = 32 + (2+2) by rfl,List.take_add,List.drop_drop]
  rw [List.take_add,List.drop_drop]

theorem configImage {s : SvmState} {st ix : Ptr} {state : Raw} {xs : Bytes}
    (im : BytesAt s st state.data) (input : BytesAt s ix xs)
    (ss : state.data.length = 51) (len : xs.length = 52) :
    GovernCopy.Image s st ix state xs := by
  refine ⟨AccountImage.asByte im 50 (by omega),OwnerRead.wordAt im 42 (by omega),
    OwnerMove.arg input (by omega),?_,OwnerRead.read16 input 48 (by omega),
    OwnerRead.read16 input 50 (by omega)⟩
  intro j lo hi
  have le : j.toNat ≤ 40 := UInt64.le_iff_toNat_le.mp hi
  have eq := read64 input j.toNat (by omega)
  rw [UInt64.ofNat_toNat] at eq
  exact eq

theorem configWrite {s : SvmState} {m st ix : Ptr} {a b xs : Bytes}
    (market : BytesAt s m a) (state : BytesAt s st b) (input : BytesAt s ix xs)
    (ms : a.length = 83) (ss : b.length = 51) (len : xs.length = 52)
    (sep : m.toNat+83 ≤ st.toNat) (last : st.toNat+51 ≤ ix.toNat) (rev : UInt64) :
    OwnerDual.Both s ((GovernCopy.copied s m ix).writeU64 (st+42) rev) m st
      (put a 47 (config xs)) (write64 b 42 rev) := by
  have h := layout input len sep last
  have size : (config xs).length = 36 := by simp [config,asBytes,width]
  have fit : 47 + (config xs).length ≤ a.length := by omega
  have left : StoreImage.Updated s (GovernCopy.copied s m ix) m (put a 47 (config xs)) := by
    apply StoreImage.put market 47 (config xs) fit (by omega)
    · rw [configBytes xs len]
      apply Output.slice input 16 36
      intro j hj
      rw [UInt64.ofNat_add,← UInt64.add_assoc]
      exact OwnerBytes.inside s (m+47) (ix+16) 36 j hj
    · intro x no
      rw [size] at no
      exact memCopyBytes_outside _ _ _ _ _ h.dst no
    · rfl
  have a' := OwnerDual.leftStep (OwnerDual.start market state (by rw [ms]; exact sep))
    left (overwrite a (config xs) 47 fit).1
  exact OwnerDual.rightStep a' (StoreImage.word a'.right 42 rev (by omega))
    (length64 _ _ _ (by omega))

def changed (st : Raw) (v : UInt8) (n : UInt64) : Raw :=
  {st with data := put st.data 42 (encode 8 n.toNat ++ [v])}

def configured (market state : Raw) (xs : Bytes) (n : UInt64) : Raw × Raw :=
  ({market with data := put market.data 47 (config xs)},{state with data := write64 state.data 42 n})

def statusAllowed (st : Raw) (ix : Bytes) :=
  word st 42 == OwnerMove.amount ix &&
    transition (byte st 50) (UInt8.ofNat (read ix 16 1))

def configAllowed (st : Raw) (ix : Bytes) :=
  word st 42 == OwnerMove.amount ix && byte st 50 == 0 && feed ix != 0 &&
    read ix 48 2 ≤ 10000 && read ix 50 2 < 10000 && read ix 50 2 ≤ read ix 48 2

theorem configGuard {s : SvmState} {st ix : Ptr} {state : Raw} {xs : Bytes}
    (im : GovernCopy.Image s st ix state xs) :
    GovernCopy.permitted s st ix = configAllowed state xs := by
  have zero : GovernCopy.feed s ix = 0 ↔ feed xs = 0 := by
    simp only [GovernCopy.feed,UInt64.or_eq_zero_iff,feed,GovernCopy.feedZero im,and_assoc]
  have ten : (10000:UInt16).toNat = 10000 := rfl
  apply Bool.eq_iff_iff.mpr
  simp only [GovernCopy.permitted,configAllowed,im.expected,im.current,im.revision,OwnerMove.amount,
    Bool.and_eq_true,decide_eq_true_eq,bne_iff_ne,Ne,zero,UInt16.le_iff_toNat_le,
    UInt16.lt_iff_toNat_lt,ten,im.initial,im.maintenance]

def Result (s : SvmState) (m st : Ptr) (state : Raw) (guard : Bool)
    (update : UInt64 → Raw × Raw) (step : SvmStep Unit) : Prop :=
  if guard then
    match Transfer.next (word state 42) with
    | none => ∃ u, step = .err 6010 u ∧ traceOf u = traceOf s
    | some v => ∃ u, step = .ok () u ∧
        OwnerDual.Both s u m st (update v).1.data (update v).2.data
  else step = .err 6007 s

theorem status {s : SvmState} {m st ix : Ptr} {a b : Raw} {xs : Bytes}
    (market : BytesAt s m a.data) (state : BytesAt s st b.data) (input : BytesAt s ix xs)
    (ms : a.data.length = 83) (ss : b.data.length = 51) (len : xs.length = 17)
    (sep : m.toNat+83 ≤ st.toNat) :
    Result s m st b (statusAllowed b xs)
      (fun n => (a,changed b (UInt8.ofNat (read xs 16 1)) n)) (Govern.setStatus st ix s) := by
  have room := state.fits
  have prev : s.readU8 (st+50) = byte b 50 := AccountImage.asByte state 50 (by omega)
  have rev : s.readU64 (st+42) = word b 42 := OwnerRead.wordAt state 42 (by omega)
  have v : s.readU8 (ix+16) = UInt8.ofNat (read xs 16 1) := decodeByte input 16 (by omega)
  rw [GovernProof.statusStep _ _ _ (by omega),prev,rev,v,OwnerMove.arg input (by omega)]
  unfold Result statusAllowed
  dsimp only
  split
  · cases Transfer.next (word b 42) with
    | none => exact ⟨_,rfl,rfl⟩
    | some n =>
      have write := statusWrite state ss (UInt8.ofNat (read xs 16 1)) n
      exact ⟨_,rfl,OwnerDual.rightStep (OwnerDual.start market state (by rw [ms]; exact sep)) write
        (overwrite _ _ _ (by simp [ss,width])).1⟩
  · rfl

theorem configuration {s : SvmState} {m st ix : Ptr} {a b : Raw} {xs : Bytes}
    (market : BytesAt s m a.data) (state : BytesAt s st b.data) (input : BytesAt s ix xs)
    (ms : a.data.length = 83) (ss : b.data.length = 51) (len : xs.length = 52)
    (sep : m.toNat+83 ≤ st.toNat) (last : st.toNat+51 ≤ ix.toNat) :
    Result s m st b (configAllowed b xs) (configured a b xs) (Govern.configure m st ix s) := by
  have im := configImage state input ss len
  rw [GovernCopy.configStep _ _ _ _ (layout input len sep last),configGuard im,im.revision]
  unfold Result
  split
  · cases Transfer.next (word b 42) with
    | none => exact ⟨_,rfl,rfl⟩
    | some n => exact ⟨_,rfl,configWrite market state input ms ss len sep last n⟩
  · rfl

end Program.GovernEdit
