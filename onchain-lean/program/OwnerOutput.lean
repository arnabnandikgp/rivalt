import OwnerScratch
import Output

/-! Characterize the bytes written by the membership insertion program. -/
namespace Program.OwnerOutput
open LeanSVM LeanSVM.Verify Venue Venue.Membership Wire CashWire
open OwnerScan Output

def fields := (List.range 11).map (fun i => encode 8 (OwnerFresh.value i).toNat)

theorem empty {s : SvmState} {p : Ptr} {id : UInt32} (slot : OwnerFresh.Empty s p id) :
    Span s p (Membership.fresh id).2 := by
  have shape : (Membership.fresh id).2 = encode 4 id.toNat ++ (fields.flatten ++ encode 4 0) := by
    simp only [Membership.fresh,List.append_assoc]
    congr 1
  rw [shape]
  apply join (width _ _) (word32 (by rw [slot.market]))
  apply join (n := 88) (by decide)
  · apply blocks (n := 8)
    · intro x hx
      simp only [fields,List.mem_map] at hx
      obtain ⟨_,_,rfl⟩ := hx
      exact width _ _
    intro i hi
    simp only [fields,List.length_map,List.length_range] at hi
    simp only [fields,List.getElem_map,List.getElem_range,UInt64.add_assoc,← UInt64.ofNat_add]
    apply word64
    rw [← OwnerFresh.fieldPtr,slot.words i hi]
  · apply word32
    rw [UInt64.add_assoc,← UInt64.ofNat_add]
    change (s.readU32 (p+92)).toNat = 0
    rw [slot.orders]; rfl

theorem boundary {s post : SvmState} {m n : Ptr} {raw : Raw} {id : UInt32} {idx : Nat}
    (im : OwnerIndex.Image s m n raw)
    (ins : OwnerFresh.Inserted s post m (m+154) n id.toUInt64 idx)
    (le : idx ≤ n.toNat) (k : Nat) (hk : k < 1698)
    (seq : k < 101 ∨ 109 ≤ k) (count : k < 150 ∨ 154 ≤ k)
    (outside : k < 154 + 96*idx ∨ 162 + 96*(n.toNat+1) ≤ k) :
    post.mem (m+UInt64.ofNat k) = s.mem (m+UInt64.ofNat k) := by
  have fits := im.fits
  have room := im.room
  have ptr : (m+UInt64.ofNat k).toNat = m.toNat+k := u64_add_ofNat_toNat_noWrap (by omega)
  have base : (m+154).toNat = m.toNat+154 :=
    u64_add_ofNat_toNat_noWrap (k := 154) (by omega)
  have a := locate _ (OwnerIndex.capacity im) idx (by omega)
  have b := (OwnerFresh.layout m n fits room).tail
  have head : (m+101).toNat = m.toNat+101 :=
    u64_add_ofNat_toNat_noWrap (k := 101) (by omega)
  have len : (m+150).toNat = m.toNat+150 :=
    u64_add_ofNat_toNat_noWrap (k := 150) (by omega)
  apply ins.frame
  · unfold inSpanNat; omega
  · unfold inSpanNat; omega
  · omega

theorem moved {s post : SvmState} {m n : Ptr} {raw : Raw} {id : UInt32} {idx : Nat}
    (im : OwnerIndex.Image s m n raw) (bytes : OwnerImage.BytesAt s m raw.data)
    (ins : OwnerFresh.Inserted s post m (m+154) n id.toUInt64 idx)
    (j : Nat) (lo : idx ≤ j) (hi : j < n.toNat) :
    Span post (loc (m+154) (j+1)) ((raw.data.drop (154+96*j)).take 96) := by
  apply slice bytes
  intro i lt
  have fits := im.fits
  have room := im.room
  have base : (m+154).toNat = m.toNat+154 :=
    u64_add_ofNat_toNat_noWrap (k := 154) (by omega)
  have off := locate _ (OwnerIndex.capacity im) (j+1) (by omega)
  have add : (loc (m+154) (j+1)+UInt64.ofNat i).toNat =
      (loc (m+154) (j+1)).toNat + i := u64_add_ofNat_toNat_noWrap (by omega)
  have last := (OwnerFresh.layout m n fits room).tail
  rw [ins.moved _ (by omega) (by omega)]
  congr 1
  rw [← UInt64.toNat_inj,u64_sub_toNat_noWrap (by change 96 ≤ _; omega),
    show (96:UInt64).toNat = 96 by rfl,add,off,
    u64_add_ofNat_toNat_noWrap (k := 154+96*j+i) (by omega)]
  omega

theorem slotBytes {s post : SvmState} {m n : Ptr} {raw : Raw} {id : UInt32} {idx : Nat}
    (im : OwnerIndex.Image s m n raw) (bytes : OwnerImage.BytesAt s m raw.data)
    (ins : OwnerFresh.Inserted s post m (m+154) n id.toUInt64 idx)
    (le : idx ≤ n.toNat) (j : Nat) (h : j < ((slots raw).take idx ++
      Membership.fresh id :: (slots raw).drop idx).length) :
    Span post (loc (m+154) j) (((slots raw).take idx ++
      Membership.fresh id :: (slots raw).drop idx)[j]).2 := by
  have size : (slots raw).length = n.toNat := by simp [slots,im.count]
  have pre : ((slots raw).take idx).length = idx := by simp [size,le]
  have room := im.room
  by_cases small : j < idx
  · rw [List.getElem_append_left (by omega),List.getElem_take]
    simp only [slots,List.getElem_map,List.getElem_range]
    apply slice bytes
    intro i lt
    have eq : loc (m+154) j + UInt64.ofNat i = m+UInt64.ofNat (154+96*j+i) := by
      rw [loc,UInt64.ofNat_add,UInt64.ofNat_add,UInt64.ofNat_mul,UInt64.add_assoc,
        UInt64.add_assoc,UInt64.add_assoc]; rfl
    rw [eq]
    exact boundary im ins le _ (by omega) (by omega) (by omega) (by omega)
  rw [List.getElem_append_right (by omega)]
  by_cases same : j = idx
  · subst j
    simp only [pre,Nat.sub_self,List.getElem_cons_zero]
    apply empty
    simpa using ins.slot
  simp only [List.length_append,List.length_cons,List.length_drop,pre,size] at h
  have shift : j - ((slots raw).take idx).length = (j-idx-1)+1 := by omega
  simp only [shift,List.getElem_cons_succ,List.getElem_drop]
  simp only [slots,List.getElem_map,List.getElem_range]
  have ok := moved im bytes ins (idx+(j-idx-1)) (by omega) (by omega)
  rw [show idx+(j-idx-1)+1 = j by omega] at ok
  exact ok

theorem packed {s post : SvmState} {m n : Ptr} {raw out : Raw} {id : UInt32} {idx : Nat}
    (im : OwnerIndex.Image s m n raw) (bytes : OwnerImage.BytesAt s m raw.data)
    (ins : OwnerFresh.Inserted s post m (m+154) n id.toUInt64 idx)
    (le : idx ≤ n.toNat) (shape : slots out =
      (slots raw).take idx ++ Membership.fresh id :: (slots raw).drop idx)
    (valid : ∀ x ∈ slots out, SlotWire.consistent x)
    (len : (slots out).length = n.toNat+1) :
    Span post (m+150) (pack (slots out)) := by
  rw [pack,List.append_assoc]
  apply join (width _ _) (word32 (ins.count.trans len.symm))
  rw [UInt64.add_assoc,show (150:UInt64)+UInt64.ofNat 4 = 154 by rfl]
  apply join (SlotWire.bodySize _ valid)
  · apply blocks (n := 96)
    · intro x hx
      obtain ⟨y,hy,rfl⟩ := List.mem_map.mp hx
      exact (valid y hy).1
    intro i hi
    simp only [shape,List.getElem_map,UInt64.ofNat_mul]
    exact slotBytes im bytes ins le i (by simpa [shape] using hi)
  · apply word64
    rw [len,UInt64.ofNat_mul,UInt64.ofNat_add,UInt64.ofNat_toNat]
    exact congrArg UInt64.toNat ins.session

theorem written {s post : SvmState} {m n : Ptr} {raw out : Raw} {id : UInt32} {idx : Nat}
    (im : OwnerIndex.Image s m n raw) (bytes : OwnerImage.BytesAt s m raw.data)
    (ins : OwnerFresh.Inserted s post m (m+154) n id.toUInt64 idx)
    (gap : Placement.Gap (slots raw) id.toNat idx) (shape : slots out =
      (slots raw).take idx ++ Membership.fresh id :: (slots raw).drop idx)
    (sorted : (slots raw).Pairwise before) (yes : update raw id = some out) :
    OwnerImage.BytesAt post m out.data := by
  obtain ⟨_,size,pre,middle,next,ys,hp,_,_,bound,vector,pad⟩ := updateFrame im.size sorted yes
  have count : (slots raw).length = n.toNat := by simp [slots,im.count]
  have le := gap.bound
  rw [count] at le
  have room := im.room
  have valid : ∀ x ∈ ys, SlotWire.consistent x := by
    intro x hx
    rcases List.mem_cons.mp (hp.mem_iff.mp hx) with rfl|hx
    · exact SlotWire.freshBlock id
    · exact SlotWire.oldBlock _ im.size (by rw [← im.count]; omega) x hx
  obtain ⟨_,rfl,_⟩ := SlotWire.unpack bound valid vector
  have len := hp.length_eq
  rw [List.length_cons,count] at len
  rw [len] at vector pad
  have fits := im.fits
  refine ⟨by omega,?_⟩
  suffices h : Span post (m+UInt64.ofNat 0) (out.data.drop 0) by
    simpa [Span] using h
  apply cover 0 101 (by omega)
  · rw [List.drop_zero,pre,← show raw.data.drop 0 = raw.data by rfl]
    apply slice bytes
    intro i hi
    rw [UInt64.add_assoc,← UInt64.ofNat_add]
    exact boundary im ins le _ (by omega) (by omega) (by omega) (by omega)
  apply cover 101 8 (by omega)
  · apply atWord (by omega)
    rw [← UInt64.toNat_inj,next,← im.sequence]
    exact ins.next
  apply cover 109 41 (by omega)
  · rw [middle]
    apply slice bytes
    intro i hi
    rw [UInt64.add_assoc,← UInt64.ofNat_add]
    exact boundary im ins le _ (by omega) (by omega) (by omega) (by omega)
  apply cover 150 (12 + 96*(n.toNat+1)) (by omega)
  · rw [vector]
    exact packed im bytes ins le shape valid len
  rw [show 150+(12+96*(n.toNat+1)) = 162+96*(n.toNat+1) by omega,pad]
  intro i hi
  rw [List.length_drop,im.size] at hi
  rw [UInt64.add_assoc,← UInt64.ofNat_add,boundary im ins le _ (by omega) (by omega)
    (by omega) (by omega),bytes.data _ (by rw [im.size]; omega),List.getElem_drop]

theorem outside {s post : SvmState} {m n : Ptr} {raw : Raw} {id : UInt32} {idx : Nat}
    (im : OwnerIndex.Image s m n raw)
    (ins : OwnerFresh.Inserted s post m (m+154) n id.toUInt64 idx)
    (le : idx ≤ n.toNat) (p : Ptr) (no : ¬ inSpanNat m 1698 p) :
    post.mem p = s.mem p := by
  have fits := im.fits
  have room := im.room
  have base : (m+154).toNat = m.toNat+154 :=
    u64_add_ofNat_toNat_noWrap (k := 154) (by omega)
  have first := locate _ (OwnerIndex.capacity im) idx (by omega)
  have last := (OwnerFresh.layout m n fits room).tail
  have head : (m+101).toNat = m.toNat+101 :=
    u64_add_ofNat_toNat_noWrap (k := 101) (by omega)
  have len : (m+150).toNat = m.toNat+150 :=
    u64_add_ofNat_toNat_noWrap (k := 150) (by omega)
  unfold inSpanNat at no
  apply ins.frame
  · unfold inSpanNat; omega
  · unfold inSpanNat; omega
  · omega

theorem afterContext {s start : SvmState} {m market pid : Ptr} {raw out : Raw} {id : UInt32}
    (ctx : OwnerIndex.context m market pid start = .ok () s)
    (im : OwnerIndex.Readable s m market raw id) (bytes : OwnerImage.BytesAt s m raw.data)
    (sorted : (slots raw).Pairwise before) (yes : update raw id = some out) :
    ∃ post, Owner.attach m market pid start = .ok () post ∧
      OwnerImage.BytesAt post m out.data ∧
      ∀ p, ¬ inSpanNat m 1698 p → post.mem p = s.mem p := by
  let n := (s.readU32 (m+150)).toUInt64
  have count : n.toNat = Wire.read raw.data 150 4 := im.count
  have ok := yes
  simp [update,Option.bind_eq_some_iff,Prod.exists] at ok
  obtain ⟨_,_,ok,_⟩ := ok
  obtain ⟨free,limit,_⟩ := add_iff.mp ok
  simp only [slots,List.length_map,List.length_range,← count] at limit
  have small : n < 16 := UInt64.lt_iff_toNat_lt.mpr limit
  have size : n ≤ 16 := UInt64.le_iff_toNat_le.mpr (Nat.le_of_lt limit)
  have ready : prepare m market pid start = .ok (m+154,n,id.toUInt64) s := by
    rw [OwnerIndex.prepareEq]
    simp only [Bind.bind,SolanaM.bind,ctx,OwnerIndex.inputs]
    unfold n at *
    rw [ite_eq_left size,im.session size,ite_eq_left free,ite_eq_left small,im.target]
  have image : OwnerIndex.Image s m n raw := ⟨im.fits,im.size,count,by omega,free,im.sequence,
    fun i hi => im.headers i (by omega) (by omega)⟩
  obtain ⟨post,idx,done,ins,gap,shape⟩ := OwnerIndex.committed ready image sorted yes
  have le := gap.bound
  simp only [slots,List.length_map,List.length_range,← count] at le
  exact ⟨post,done,written image bytes ins gap shape sorted yes,outside image ins le⟩

open OwnerEntry

structure Input (s : SvmState) (input : Ptr) (specs : List SerializedAccSpec)
    (raw listed : Raw) : Prop where
  serialized : ValidSerializedInput s input specs (OwnerEntry.wireLength s input specs)
  sizeIx : 8 ≤ OwnerEntry.wireLength s input specs
  count : specs.length = 3
  ix : OwnerImage.BytesAt s (afterAccsPtr input specs + 8) [116,223,191,72,63,82,23,90]
  size : raw.data.length = 1698
  terms : listed.data.length = 83
  sorted : (slots raw).Pairwise before
  space : 192 ≤ s.stackSp.toNat
  aboveM : s.stackSp.toNat ≤ (parent input specs).toNat
  aboveA : s.stackSp.toNat ≤ (AccountView.dataPtr (accPtr input specs 2)).toNat
  margin : OwnerImage.BytesAt s (parent input specs) raw.data
  market : OwnerImage.BytesAt s (AccountView.dataPtr (accPtr input specs 2)) listed.data

def Effects (s post : SvmState) (p : Ptr) (out : Raw) : Prop :=
  OwnerImage.BytesAt post p out.data ∧
  ∀ x : Ptr, s.stackSp.toNat ≤ x.toNat → ¬ inSpanNat p 1698 x → post.mem x = s.mem x

theorem execute {s t u : SvmState} {input : Ptr} {specs : List SerializedAccSpec}
    {raw listed out : Raw} (h : Input s input specs raw listed)
    (valid : Accounts s input specs t u)
    (yes : update raw (UInt32.ofNat (Wire.read listed.data 42 4)) = some out) :
    ∃ post, Owner.entry input s = .ok () post ∧ Effects s post (parent input specs) out := by
  have space := h.space
  have m := OwnerScratch.marginFrame s t _ _ _ (by omega) valid.1.2.2.2.1
  have offset : t.stackSp.toNat + 104 = s.stackSp.toNat := by
    rw [m.sp,u64_sub_toNat_noWrap (by change 104 ≤ _; omega),
      show (104:UInt64).toNat = 104 by rfl]; omega
  have a := OwnerScratch.marketFrame t u _ _ (by omega) valid.2.2.1
  have keep (p : Ptr) (hi : s.stackSp.toNat ≤ p.toNat) : u.mem p = s.mem p :=
    (a.keep _ (by omega)).trans (m.keep _ hi)
  have margin := OwnerScratch.keepInput (OwnerScratch.keepInput h.margin h.aboveM m)
    (by have := h.aboveM; omega) a
  have market := OwnerScratch.keepInput (OwnerScratch.keepInput h.market h.aboveA m)
    (by have := h.aboveA; omega) a
  have im := OwnerImage.readable _ _ _ _ _ margin market h.size h.terms
  have ctx := (OwnerContext.contextCheck t u (parent input specs) (accPtr input specs 2)
    (afterAccsPtr input specs + 8 + OwnerEntry.wireLength s input specs)).mpr valid.2
  obtain ⟨post,ok,data,rest⟩ := afterContext ctx im margin h.sorted yes
  have wire := OwnerImage.read64 h.ix 0 (by decide)
  have ix : s.readU64 (afterAccsPtr input specs+8) = tag := by
    rw [← UInt64.toNat_inj]
    rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at wire
    exact wire.trans (by decide)
  exact ⟨post,(accepted h.serialized h.sizeIx h.count ix post).mpr ⟨t,valid.1,ok⟩,
    data,fun x hi no => (rest x no).trans (keep x hi)⟩

theorem exactOutput {s post : SvmState} {input : Ptr} {specs : List SerializedAccSpec}
    {raw listed : Raw} (h : Input s input specs raw listed)
    (ok : Owner.entry input s = .ok () post) :
    (∃ t u, Accounts s input specs t u) ∧ ∃ out,
      update raw (UInt32.ofNat (Wire.read listed.data 42 4)) = some out ∧
      Effects s post (parent input specs) out := by
  obtain ⟨⟨t,u,valid⟩,out,yes⟩ := (OwnerScratch.entry h.serialized h.sizeIx h.count h.ix raw listed
    h.size h.terms h.sorted h.space h.aboveM h.aboveA h.margin h.market).mp ⟨post,ok⟩
  obtain ⟨actual,run,eff⟩ := execute h valid yes
  rw [ok] at run
  cases run
  exact ⟨⟨t,u,valid⟩,out,yes,eff⟩

end Program.OwnerOutput
