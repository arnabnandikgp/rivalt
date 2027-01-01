import PlacementAliasExit
import PlacementPostingRoute
import PlacementSlotResult

namespace Program.PlacementAliasExitSettle
open LeanSVM LeanSVM.Verify
open AccountView (dataPtr)
open PlacementBankInput (slots)
open PlacementTickPass (position)
open CollectSequence (bind)

variable {s v u : SvmState} {p len i ctx prior aggregate total : Ptr}
    {xs : List SerializedAccSpec}

/-- Recover completion before the reservation and count writes, using
only the actual successful settlement and the relevant address bounds. -/
theorem settled (depth : 408 ≤ v.stackSp.toNat)
    (lo : v.stackSp.toNat ≤ ctx.toNat) (hi : ctx.toNat+424 ≤ 0x400000000)
    (record : 0x400000000 ≤ (dataPtr (slots p xs len).exec).toNat)
    (width : (dataPtr (slots p xs len).exec).toNat+124 ≤ 2^64)
    (low : 0x400000000 ≤ (position p xs i+53).toNat)
    (fit : (position p xs i+53).toNat+96 < 2^64)
    (ok : PlacementPostingRoute.settle s p len xs i ctx prior aggregate total v = .ok () u) :
    PlacementExtras.complete (v.readU64 (ctx+24)) (v.readU64 (ctx+32)) = true := by
  rw [PlacementPostingRoute.settle,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),
    bind (RouteRule.wordLoad ..),bind (RouteRule.byteLoad ..),bind_ok_iff] at ok
  obtain ⟨⟨⟩,w,revision,run⟩ := ok
  have same := ((require_ok_iff ..).mp revision).2
  subst w
  obtain ⟨⟨⟩,w,reserved,fee⟩ := (bind_ok_iff ..).mp run
  have same := ((require_ok_iff ..).mp reserved).2
  subst w
  rw [bind (RouteRule.wordLoad ..),PlacementPostingRoute.write,bind_ok_iff] at fee
  obtain ⟨⟨⟩,t,change,rest⟩ := fee
  obtain ⟨⟨⟩,_,finish,_⟩ := (bind_ok_iff ..).mp rest
  obtain ⟨_,_,_,_,keep⟩ := PlacementSlotResult.stored (Nat.le_of_lt fit) change
  have level : t.stackSp = v.stackSp := by
    obtain ⟨_,_,_,rfl⟩ := PlacementSlotResult.result.mp change
    rfl
  have full := PlacementAliasExit.complete (by rw [level];exact depth) (by rw [level];exact lo)
    hi record width finish
  have word (n : Nat) (small : n ≤ 32) :
      t.readU64 (ctx+UInt64.ofNat n) = v.readU64 (ctx+UInt64.ofNat n) := by
    have pos : (ctx+UInt64.ofNat n).toNat = ctx.toNat+n := u64_add_ofNat_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => keep j (.inl (by omega)))
  have count : t.readU64 (ctx+24) = v.readU64 (ctx+24) := word 24 (by decide)
  have mask : t.readU64 (ctx+32) = v.readU64 (ctx+32) := word 32 (by decide)
  rw [count,mask] at full
  exact full

end Program.PlacementAliasExitSettle
