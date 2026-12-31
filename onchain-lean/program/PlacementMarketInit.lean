import PlacementMarketShift
import PlacementRecord

namespace Program.PlacementMarketInit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FundChunk (Chunk)
open StoreImage (Updated)
open PlacementMarketMove (Room slot)
variable {s : SvmState} {ma p : Ptr} {n i : Nat}

def blank (target : UInt32) :=
  write64 (Wire.put (List.replicate 96 0) 0 (encode 4 target.toNat)) 76 1

theorem first (s : SvmState) (nz : p ≠ 0) (fit : p.toNat+96 ≤ 2^64) (target : UInt32) :
    ∃ u, memset p 0 96 s = .ok () u ∧
      Chunk s ((u.writeU32 p target).writeU64 (p+76) 1) p 96 (blank target) := by
  obtain ⟨u,op,zero⟩ := PlacementRecord.erase p 96 s nz fit
  change Chunk s u p 96 (List.replicate 96 0) at zero
  have head := FundChunk.small u p target (by omega)
  let xs := Wire.put (List.replicate 96 0) 0 (encode 4 target.toNat)
  have len : xs.length = 96 := by
    unfold xs
    rw [(overwrite _ _ _ (by rw [width,List.length_replicate];decide)).1,List.length_replicate]
  have top : Updated u (u.writeU32 p target) p xs := by
    apply StoreImage.put zero.write.data 0 (encode 4 target.toNat)
      (by rw [width,List.length_replicate];decide) (by rw [width];decide)
    · rw [show p+UInt64.ofNat 0 = p by simp]
      exact head.write.data.data
    · rw [show p+UInt64.ofNat 0 = p by simp]
      exact head.write.frame
    · rfl
  have last := StoreImage.word top.data 76 1 (by rw [len];decide)
  have size : (blank target).length = 96 := by
    change (write64 xs 76 1).length = 96
    unfold write64
    rw [(overwrite _ _ _ (by rw [width,len];decide)).1,len]
  have mid := StoreImage.compose zero.write top (by rw [zero.len,len])
  refine ⟨u,op,size,?_,zero.level⟩
  exact StoreImage.compose mid last (len.trans size.symm)

theorem tail (h : Room ma) (hi : n < 16) (s : SvmState) :
    inputAddr (slot ma (n+1)) 8 s = .ok (slot ma (n+1)) s := by
  have := h.low
  have := h.high
  have := h.pos (n+1) (by omega)
  exact inputAddr_ok (by omega) (by change (slot ma (n+1)).toNat+8 < 2^64;omega) s

end Program.PlacementMarketInit
