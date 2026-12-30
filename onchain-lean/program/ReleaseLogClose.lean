import ReleaseLogHeader

namespace Program.ReleaseLogClose
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents EventBuffer FundBuffer

/-! Both encodings install their own length after writing the body.
The earlier pointer is still the one the log operation consumes. -/
def finish (p n : Ptr) : SolanaM Unit := do
  storeU64 p 8 n
  sysLogData p 1

variable {s t : SvmState} {p v n : Ptr} {xs : Bytes}

theorem close (pre : Prefix 256 s t p (descriptor p v ++ xs) n.toNat)
    (size : n.toNat ≤ 240) :
    ∃ u, finish p n t = .ok () u ∧ GovernEmit.Emits s u xs ∧ u.stackSp = t.stackSp := by
  have room := pre.frame.room
  have top := s.stackSp.toNat_lt
  have pos : (p+8).toNat = p.toNat+8 := u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have hd := (appendRead _ _ _ _ pre.frame.bytes).1
  have first : BytesAt t p (encode 8 (p+16).toNat) :=
    ⟨by rw [width];omega,(appendRead _ _ _ _ hd).1⟩
  have read := read64 first 0 (by rw [width];decide)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,Wire.read,List.drop_zero,
    List.take_of_length_le (by rw [width];decide),roundTrip _ _ (p+16).toNat_lt] at read
  let w := t.writeU64 (p+8) n
  have ptr : w.readU64 p = p+16 := by
    unfold w
    rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
    exact UInt64.toNat_inj.mp read
  have len : (descriptor p v).length = 16 := by simp [descriptor,width]
  have done := ReleaseBuffer.replace (u := w) pre len (fun j ge =>
    MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)) rfl ptr n
    (SvmState.readU64_writeU64_same ..) size
  have total := pre.length
  rw [List.length_append,len] at total
  have op := finishAt n (by decide) done.frame (by omega)
  exact ⟨_,(bind_ok_iff ..).mpr ⟨(),w,rfl,op⟩,
    ⟨OwnerEmit.loggedTrace _ done.frame.trace,done.frame.keeps⟩,rfl⟩

theorem indexed {m q : Ptr} {ys zs : Bytes}
    (pre : Prefix 256 s t p (descriptor p v ++ xs) 87) (a : Source s m ys) (b : Source s q zs)
    (y : ys.length = 75) (z : zs.length = 75) :
    ∃ u, (do memcpy (p+16+87) m 75; memcpy (p+16+162) q 75; finish p 237) t = .ok () u ∧
      GovernEmit.Emits s u (xs ++ ys ++ zs) ∧ u.stackSp = t.stackSp := by
  obtain ⟨u,x,h⟩ := pre.copy a 75 y
  obtain ⟨w,j,k⟩ := h.copy b 75 z
  have post : Prefix 256 s w p (descriptor p v ++ (xs ++ ys ++ zs)) (237 : Ptr).toNat := by
    simp only [List.append_assoc] at k ⊢
    exact k
  obtain ⟨last,op,emit,lev⟩ := close post (by decide)
  exact ⟨last,(bind_ok_iff ..).mpr ⟨(),u,x,(bind_ok_iff ..).mpr ⟨(),w,j,op⟩⟩,emit,
    lev.trans ((CollectLogLevel.copy _ _ _ _ _ _ j).trans (CollectLogLevel.copy _ _ _ _ _ _ x))⟩

theorem inactive (pre : Prefix 256 s t p (descriptor p v ++ xs) 87) :
    ∃ u, (do storeU16 (p+16) 87 0; finish p 89) t = .ok () u ∧
      GovernEmit.Emits s u (xs ++ [0,0]) ∧ u.stackSp = t.stackSp := by
  have out := half pre.frame (p+16+87) 0 pre.atEnd (by rw [pre.length];decide)
  rw [List.append_assoc] at out
  have post : Prefix 256 s (t.writeU16 (p+16+87) 0) p (descriptor p v ++ (xs ++ [0,0])) (89 : Ptr).toNat := by
    refine ⟨out,?_⟩
    rw [← List.append_assoc, List.length_append,pre.length]
    rfl
  obtain ⟨u,op,emit,lev⟩ := close post (by decide)
  exact ⟨u,(bind_ok_iff ..).mpr ⟨(),_,rfl,op⟩,emit,lev⟩

end Program.ReleaseLogClose
