import PlacementMarketInit
import PlaceIndex

namespace Program.PlacementMarketInsert
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FundChunk (Chunk)
open PlacementInsert (ptr)
open PlacementMarketMove (Room slot)
open PlacementMarketShift (Cut Moved)
open PlacementMarketInit (blank)
open CollectSequence (bind)
variable {s t : SvmState} {ma : Ptr} {n i : Nat} {target : UInt32}

structure Writes (s t : SvmState) (ma : Ptr) (i n : Nat) (target : UInt32) : Prop where
  result : ∃ u v w, Moved s u ma i n ∧ Chunk u v (slot ma i) 96 (blank target) ∧
    Chunk v w (slot ma (n+1)) 8 (encode 8 0) ∧ Chunk w t (ma+150) 4 (encode 4 (n+1))

theorem full (count : 16 ≤ (s.readU32 (ma+150)).toNat) (target : UInt32) :
    PlacementInsert.insert ma target s = .err 6011 s := by
  have bad : ¬(s.readU32 (ma+150)).toUInt64 < 16 := by
    rw [UInt64.lt_iff_toNat_lt,UInt32.toNat_toUInt64];exact Nat.not_lt.mpr count
  simp only [PlacementInsert.insert,Bind.bind,SolanaM.bind,loadU32,rawLoadU32,SolanaM.require,
    decide_eq_true_eq,bad]
  rfl

theorem run (h : Room ma) (count : (s.readU32 (ma+150)).toNat = n)
    (hi : n < 16) (cut : Cut s ma target.toUInt64 i n) :
    ∃ t, PlacementInsert.insert ma target s = .ok (UInt64.ofNat i) t ∧ Writes s t ma i n target := by
  have le := cut.1
  have := h.high
  have := h.low
  have atI := h.pos i (by omega)
  have atN := h.pos (n+1) (by omega)
  have atH : (ma+150).toNat = ma.toNat+150 := u64_add_ofNat_toNat_noWrap (k:=150) (by omega)
  have eq : (s.readU32 (ma+150)).toUInt64 = UInt64.ofNat n := by
    rw [← UInt64.toNat_inj,UInt32.toNat_toUInt64,count,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have read : loadU32 ma 150 s = .ok (s.readU32 (ma+150)) s := rfl
  have ok : SolanaM.require (UInt64.ofNat n < 16) 6011 s = .ok () s := by
    have good : UInt64.ofNat n < 16 := by
      rw [UInt64.lt_iff_toNat_lt,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)];exact hi
    simp [SolanaM.require,good,SolanaM.pure]
  obtain ⟨u,moved,fr⟩ := PlacementMarketShift.run h hi cut
  obtain ⟨v,zero,row⟩ := PlacementMarketInit.first u
    (show slot ma i ≠ 0 by rw [ne_eq,← UInt64.toNat_inj,UInt64.toNat_zero];omega) (by omega) target
  let w := (v.writeU32 (slot ma i) target).writeU64 (slot ma i+76) 1
  let z := w.writeU64 (slot ma (n+1)) 0
  have pos : UInt64.ofNat n + 1 = UInt64.ofNat (n+1) := by rw [UInt64.ofNat_add];rfl
  have width : (UInt64.ofNat (n+1)).toUInt32.toNat = n+1 := by
    rw [UInt64.toNat_toUInt32,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega),Nat.mod_eq_of_lt (by omega)]
  have last := FundChunk.small z (ma+150) (UInt64.ofNat (n+1)).toUInt32 (by omega)
  rw [width] at last
  refine ⟨_,?_,⟨u,w,z,fr,row,FundChunk.word w (slot ma (n+1)) 0 (by omega),last⟩⟩
  rw [PlacementInsert.insert,bind read,eq,bind ok,bind moved,← show slot ma i = ptr ma (UInt64.ofNat i) by rfl,
    bind (h.address i (by omega) u),bind zero,pos,
    ← show slot ma (n+1) = ptr ma (UInt64.ofNat (n+1)) by rfl]
  have a : storeU32 (slot ma i) 0 target v = .ok () (v.writeU32 (slot ma i) target) := by
    simp only [storeU32,rawStoreU32,UInt64.add_zero]
  have b : storeU64 (slot ma i) 76 1 (v.writeU32 (slot ma i) target) = .ok () w := rfl
  rw [bind a,bind b,bind (PlacementMarketInit.tail h hi w)]
  simp only [Bind.bind,SolanaM.bind,storeU64,rawStoreU64,storeU32,rawStoreU32,UInt64.add_zero]
  rfl

end Program.PlacementMarketInsert
