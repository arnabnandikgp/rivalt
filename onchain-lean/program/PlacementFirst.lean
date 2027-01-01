import PlacementPosting
import PlacementFundedSlot
import OwnerFresh

namespace Program.PlacementFirst
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OwnerFresh (fresh metadata Empty)
variable {s : SvmState} {ma : Ptr} {market : UInt32}

def image (s : SvmState) (ma : Ptr) (market : UInt32) :=
  metadata (fresh s (ma+154) market) ma (ma+154) 0

theorem build :
    PlacementPosting.first ma market s = .ok () (image s ma market) := by
  simp only [PlacementPosting.first,Bind.bind,SolanaM.bind,storeU32,rawStoreU32,storeU64,
    rawStoreU64,UInt64.add_zero,image,metadata,fresh,OwnerFresh.fields]
  rfl

/-- Initialize a previously empty cross portfolio. The dormant session
word moves to immediately after the first position. The sequence update
belongs to exit, so the original sequence is retained at this step. -/
theorem created (fit : ma.toNat+1698 ≤ 2^64) :
    ∃ t, PlacementPosting.first ma market s = .ok () t ∧
      Empty t (ma+154) market ∧ t.readU32 (ma+150) = 1 ∧
      t.readU64 (ma+154+96) = 0 ∧ traceOf t = traceOf s ∧
      ∀ z : Ptr, z.toNat < ma.toNat+150 ∨ ma.toNat+258 ≤ z.toNat → t.mem z = s.mem z := by
  have a : (ma+150).toNat = ma.toNat+150 := u64_add_ofNat_toNat_noWrap (k := 150) (by omega)
  have b : (ma+154).toNat = ma.toNat+154 := u64_add_ofNat_toNat_noWrap (k := 154) (by omega)
  have c : (ma+154+96).toNat = (ma+154).toNat+96 := u64_add_ofNat_toNat_noWrap (k := 96) (by omega)
  obtain ⟨pre,keep⟩ := OwnerFresh.newSlot s (ma+154) market (by omega)
  let x := fresh s (ma+154) market
  let y := x.writeU64 (ma+154+96) 0
  let t := y.writeU32 (ma+150) 1
  have frame (z : Ptr) (left : z.toNat < ma.toNat+150 ∨ ma.toNat+154 ≤ z.toNat)
      (right : z.toNat < ma.toNat+250 ∨ ma.toNat+258 ≤ z.toNat) : t.mem z = x.mem z :=
    (MemBytes.writeU32_mem_outside y (ma+150) z 1 (by omega) (by omega)).trans
      (MemBytes.writeU64_mem_outside x (ma+154+96) z 0 (by omega) (by omega))
  refine ⟨t,build,⟨?_,?_,?_⟩,MemBytes.readU32_writeU32_self ..,?_,rfl,?_⟩
  · exact (MemBytes.readU32_of_mem_eq (by omega)
      (fun z lo hi => frame z (by omega) (by omega))).trans pre.market
  · intro i lt
    have off := OwnerFresh.fieldOffset (ma+154) (by omega) i lt
    exact (MemBytes.readU64_of_mem_eq (by omega)
      (fun z lo hi => frame z (by omega) (by omega))).trans (pre.words i lt)
  · have off : (ma+154+92).toNat = (ma+154).toNat+92 :=
      u64_add_ofNat_toNat_noWrap (k := 92) (by omega)
    exact (MemBytes.readU32_of_mem_eq (by omega)
      (fun z lo hi => frame z (by omega) (by omega))).trans pre.orders
  · exact (MemBytes.readU64_writeU32_disj y (ma+150) (ma+154+96) 1 (by omega)
      (by omega) (by omega)).trans (SvmState.readU64_writeU64_same ..)
  · intro z out
    exact (frame z (by omega) (by omega)).trans (keep z (by unfold inSpanNat;omega))

end Program.PlacementFirst
