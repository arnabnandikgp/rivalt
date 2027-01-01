import TickExit
import BankWire

namespace Program.PlacementAliasExitTick
open LeanSVM LeanSVM.Verify Venue OwnerImage WideMemory TickCell
open CollectSequence (bind)
open TickCounter (Layout)

/-! A successful removal can touch the page and its stack scratch. This
frame does not require a previously admitted tick or an original page. -/
variable {s t : SvmState} {a p m : Ptr} {i : Nat}

theorem fields (s : SvmState) (m : Ptr) :
    ∃ x, TickMemberActive.Fields s m x := by
  refine ⟨⟨FundSigned.signed (value s (m+27)),FundSigned.signed (value s (m+43)),
    FundSigned.signed (value s (m+59))⟩,?_⟩
  exact ⟨(FundSigned.valid _ (size ..)).symm,(FundSigned.valid _ (size ..)).symm,
    (FundSigned.valid _ (size ..)).symm⟩

theorem mutate (lay : Layout a i) (depth : 112 ≤ s.stackSp.toNat)
    (lo : s.stackSp.toNat ≤ m.toNat) (sep : m.toNat+83 ≤ a.toNat)
    {count : UInt32} {whole : Ptr} {clear : Bool}
    (ok : TickBody.mutate a (ptr a i) m (wholeAt a i) (UInt64.ofNat i)
      count whole false clear none s = .ok () t) :
    t.stackSp.toNat+112 = s.stackSp.toNat ∧
      ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → j.toNat < a.toNat → t.mem j = s.mem j := by
  obtain ⟨v,op,first⟩ := TickCounter.run lay s count whole false clear
  obtain ⟨mask,slot,word,cap,off⟩ := lay
  obtain ⟨x,h⟩ := fields v m
  obtain ⟨u,change,last,_⟩ := TickAdjust.run false (TickAdjust.read v (ptr a i) 0) h
    (by omega) (by omega)
  have level := last.level.trans first.level
  have room : Room u (ptr a i) 112 := ⟨by rw [level];exact depth,by rw [level];omega,by omega⟩
  obtain ⟨z,fr,check⟩ := TickPost.checked room m whole none
  have page : TickStore.applyPage a (ptr a i) m (wholeAt a i) (UInt64.ofNat i)
      count whole false clear s = .ok () u := by
    rw [TickStore.applyPage,bind op,change]
  rw [TickBody.mutate,bind page] at ok
  obtain ⟨_,_,rfl⟩ := (check t).mp ok
  refine ⟨by rw [fr.level,level],?_⟩
  intro j ge lt
  rw [fr.keep j (by rw [level];exact ge),last.keep j (by omega)]
  exact first.keep j (by unfold TickCounter.unchanged inSpanNat;omega)

theorem applyExit (lay : Layout a i) (depth : 112 ≤ s.stackSp.toNat)
    (lo : s.stackSp.toNat ≤ m.toNat) (sep : m.toNat+83 ≤ a.toNat)
    (idx : (s.readU8 (m+10)).toUInt64 = UInt64.ofNat i)
    (ok : TickExit.applyExit a m (ptr a i) s = .ok () t) :
    t.stackSp.toNat+112 = s.stackSp.toNat ∧
      ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → j.toNat < a.toNat → t.mem j = s.mem j := by
  let p := ptr a i
  have atWord : a+3881+8*UInt64.ofNat i = wholeAt a i := UInt64.add_assoc ..
  rw [TickExit.applyExit,bind (show loadU32 p 0 s = .ok (s.readU32 p) s by
      simp only [loadU32,rawLoadU32,UInt64.add_zero]),
    bind (show loadU64 p 4 s = .ok (s.readU64 (p+4)) s by rfl),
    bind (show loadU64 m 19 s = .ok (s.readU64 (m+19)) s by rfl),
    bind (WideOperation.less s _ _),bind_ok_iff] at ok
  obtain ⟨⟨⟩,v,guard,rest⟩ := ok
  have eq := ((require_ok_iff ..).mp guard).2
  subst v
  rw [bind (show loadU8 m 10 s = .ok (s.readU8 (m+10)) s by rfl),idx,bind_ok_iff] at rest
  obtain ⟨⟨⟩,v,small,tail⟩ := rest
  have eq := ((require_ok_iff ..).mp small).2
  subst v
  rw [atWord,bind (show loadU64 (wholeAt a i) 0 s = .ok (s.readU64 (wholeAt a i)) s by
    simp only [loadU64,rawLoadU64,UInt64.add_zero]),
    bind (show loadU64 m 75 s = .ok (s.readU64 (m+75)) s by rfl),bind_ok_iff] at tail
  obtain ⟨⟨⟩,v,enough,write⟩ := tail
  have eq := ((require_ok_iff ..).mp enough).2
  subst v
  exact mutate lay depth lo sep write

theorem offset (ok : Tick.cellAt a m s = .ok p t) : (s.readU8 (m+10)).toNat < 64 := by
  rw [Tick.cellAt,bind (show loadU8 m 10 s = .ok (s.readU8 (m+10)) s by rfl),bind_ok_iff] at ok
  obtain ⟨⟨⟩,_,req,_⟩ := ok
  have small := UInt64.lt_iff_toNat_lt.mp (of_decide_eq_true ((require_ok_iff ..).mp req).1)
  rw [UInt8.toNat_toUInt64] at small
  exact small

theorem page {xs : Wire.Bytes} (im : BytesAt s a xs) (len : xs.length = 4393) :
    ∃ raw : CashWire.Raw, BytesAt s a raw.data ∧ raw.data.length = 4393 :=
  ⟨⟨⟨0,0,false⟩,false,false,xs⟩,im,len⟩

theorem depart (depth : 224 ≤ s.stackSp.toNat) (lo : s.stackSp.toNat ≤ m.toNat)
    (sep : m.toNat+83 ≤ a.toNat) (top : a.toNat+4393 ≤ 2^64)
    (ok : Tick.depart a m s = .ok () t) :
    t.stackSp.toNat+224 = s.stackSp.toNat ∧
      ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → j.toNat < a.toNat → t.mem j = s.mem j := by
  rw [TickExit.parts,bind_ok_iff] at ok
  obtain ⟨p,v,read,run⟩ := ok
  let i := (s.readU8 (m+10)).toNat
  have off : i < 64 := offset read
  obtain ⟨raw,im,len⟩ := page (BankWire.image (s := s) top) (BankWire.length s a 4393)
  have id : s.readU8 (m+10) = UInt8.ofNat i := UInt8.ofNat_toNat.symm
  obtain ⟨y,fr,cell⟩ := TickInspect.selected im len (by omega) (by omega) off id
  obtain ⟨_,_,eq,same⟩ := (cell p v).mp read
  subst p v
  have first := fr.level
  have pos : (m+10).toNat = m.toNat+10 := u64_add_ofNat_toNat_noWrap (k := 10) (by omega)
  have same : y.readU8 (m+10) = s.readU8 (m+10) := fr.keep _ (by omega)
  have idx : (y.readU8 (m+10)).toUInt64 = UInt64.ofNat i := by
    rw [← UInt64.toNat_inj,same,UInt8.toNat_toUInt64,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  obtain ⟨last,keep⟩ := applyExit (TickCounter.layout im len off) (by omega) (by omega) sep idx run
  exact ⟨by omega,fun j ge lt => (keep j (by omega) lt).trans (fr.keep j ge)⟩

end Program.PlacementAliasExitTick
