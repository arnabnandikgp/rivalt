import PlacementMarketInsert

namespace Program.PlacementIndividualAliasInsert
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
variable {s t u v w z : SvmState} {ctx p len q acc buf pid n a : Ptr}
    {xs : List SerializedAccSpec} {m d i : Nat}

open PlacementMarketMove (Room slot copied)
open PlacementMarketShift (Moved unchanged extend)
open PlacementInsert (shift ptr)
open PlacementMarketInsert (Writes)
variable {ma target : Ptr} {mid : UInt32} {k : Nat}

/-- Ignore which key comparison stopped the scan. Even on an arbitrary
input vector each prefix of the reverse copy is confined to that margin. -/
theorem shifted (h : Room ma) (hi : k < 16) :
    ∃ i t, i ≤ k ∧ shift ma target (UInt64.ofNat k) s = .ok (UInt64.ofNat i) t ∧
      Moved s t ma i k := by
  induction k generalizing s with
  | zero =>
    refine ⟨0,s,Nat.le_refl _,?_,unchanged s ma 0⟩
    rw [shift,dite_eq_left (by rfl)]
    rfl
  | succ n ih =>
    have ne : UInt64.ofNat (n+1) ≠ 0 := by
      rw [ne_eq,← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega),UInt64.toNat_zero]
      omega
    have sub : UInt64.ofNat (n+1)-1 = UInt64.ofNat n := by
      rw [UInt64.ofNat_add,show UInt64.ofNat 1 = 1 by rfl,UInt64.add_sub_cancel]
    have key : loadU32 (slot ma n) 0 s = .ok (s.readU32 (slot ma n)) s := by
      rw [loadU32,UInt64.add_zero];rfl
    rw [shift,dite_eq_right ne,sub,← show slot ma n = PlacementInsert.ptr ma (UInt64.ofNat n) by rfl,
      ← show slot ma (n+1) = PlacementInsert.ptr ma (UInt64.ofNat (n+1)) by rfl,
      bind (h.address n (by omega) s),bind key]
    split
    · exact ⟨n+1,s,Nat.le_refl _,rfl,unchanged s ma _⟩
    · obtain ⟨i,u,le,op,out⟩ := ih (s:=copied s ma n) (by omega)
      rw [bind (h.address (n+1) hi s),bind (OwnerBytes.copyStep s _ _ _ (h.span hi))]
      exact ⟨i,u,by omega,op,extend h hi le out⟩

theorem inserted (h : Room ma) (width : (s.readU32 (ma+150)).toNat = k) (hi : k < 16) :
    ∃ i t, i ≤ k ∧ PlacementInsert.insert ma mid s = .ok (UInt64.ofNat i) t ∧ Writes s t ma i k mid := by
  obtain ⟨i,u,le,moved,fr⟩ := shifted (target:=mid.toUInt64) (s:=s) h hi
  have := h.high
  have := h.low
  have atI := h.pos i (by omega)
  have atN := h.pos (k+1) (by omega)
  have atH : (ma+150).toNat = ma.toNat+150 := u64_add_ofNat_toNat_noWrap (k:=150) (by omega)
  have eq : (s.readU32 (ma+150)).toUInt64 = UInt64.ofNat k := by
    rw [← UInt64.toNat_inj,UInt32.toNat_toUInt64,width,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have read : loadU32 ma 150 s = .ok (s.readU32 (ma+150)) s := rfl
  have ok : SolanaM.require (UInt64.ofNat k < 16) 6011 s = .ok () s := by
    have good : UInt64.ofNat k < 16 := by
      rw [UInt64.lt_iff_toNat_lt,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)];exact hi
    simp [SolanaM.require,good,SolanaM.pure]
  obtain ⟨v,zero,row⟩ := PlacementMarketInit.first u
    (show slot ma i ≠ 0 by rw [ne_eq,← UInt64.toNat_inj,UInt64.toNat_zero];omega) (by omega) mid
  let w := (v.writeU32 (slot ma i) mid).writeU64 (slot ma i+76) 1
  let z := w.writeU64 (slot ma (k+1)) 0
  have pos : UInt64.ofNat k + 1 = UInt64.ofNat (k+1) := by rw [UInt64.ofNat_add];rfl
  have width : (UInt64.ofNat (k+1)).toUInt32.toNat = k+1 := by
    rw [UInt64.toNat_toUInt32,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega),Nat.mod_eq_of_lt (by omega)]
  have last := FundChunk.small z (ma+150) (UInt64.ofNat (k+1)).toUInt32 (by omega)
  rw [width] at last
  refine ⟨i,_,le,?_,⟨u,w,z,fr,row,FundChunk.word w (slot ma (k+1)) 0 (by omega),last⟩⟩
  rw [PlacementInsert.insert,bind read,eq,bind ok,bind moved,← show slot ma i = ptr ma (UInt64.ofNat i) by rfl,
    bind (h.address i (by omega) u),bind zero,pos,
    ← show slot ma (k+1) = ptr ma (UInt64.ofNat (k+1)) by rfl]
  have a : storeU32 (slot ma i) 0 mid v = .ok () (v.writeU32 (slot ma i) mid) := by
    simp only [storeU32,rawStoreU32,UInt64.add_zero]
  have b : storeU64 (slot ma i) 76 1 (v.writeU32 (slot ma i) mid) = .ok () w := rfl
  rw [bind a,bind b,bind (PlacementMarketInit.tail h hi w)]
  simp only [Bind.bind,SolanaM.bind,storeU64,rawStoreU64,storeU32,rawStoreU32,UInt64.add_zero]
  rfl

theorem keep (h : Room ma) (op : PlacementInsert.insert ma mid s = .ok q t)
    (j : Ptr) (away : j.toNat < ma.toNat+150 ∨ ma.toNat+1698 ≤ j.toNat) :
    t.mem j = s.mem j := by
  let n := (s.readU32 (ma+150)).toNat
  have small : n < 16 := by
    by_cases small : n < 16
    · exact small
    rw [PlacementMarketInsert.full (s:=s) (ma:=ma) (Nat.le_of_not_gt small) mid] at op
    contradiction
  obtain ⟨i,v,le,run,write⟩ := inserted (mid:=mid) (s:=s) (k:=n) h rfl small
  rw [op] at run
  have same := (SvmStep.ok.inj run).2
  rw [same]
  obtain ⟨x,y,z,moved,row,tail,size⟩ := write.result
  have atI := h.pos i (by omega)
  have atN := h.pos (n+1) (by omega)
  have atH : (ma+150).toNat = ma.toNat+150 :=
    u64_add_ofNat_toNat_noWrap (k:=150) (by have := h.high;omega)
  rw [size.frame j (by unfold inSpanNat;omega),tail.frame j (by unfold inSpanNat;omega),
    row.frame j (by unfold inSpanNat;omega),moved.bytes,ite_eq_right (by omega)]

end Program.PlacementIndividualAliasInsert
