import CancelTogetherBank

namespace Program.CancelTogetherRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open CancelIsolatedIndex (count)
open CancelClockService (slot)
variable {s u v post : SvmState}
variable {i : Nat}

open PlacementMarketMove (slot)
open CancelCrossPostRead (Readback)
variable {a m r : Ptr} {ma rec : Raw} {debit left : Ptr} {used : Nat}

theorem wordKept (fr : Frame s v used) (lo : s.stackSp.toNat ≤ a.toNat)
    (hi : a.toNat+8 ≤ 2^64) : v.readU64 a = s.readU64 a :=
  MemBytes.readU64_of_mem_eq hi (fun j ge _ => fr.keep _ (by omega))

/-- The generation and execution nonce refer to the original bank,
even if keeper checks consumed scratch space after the clock read. -/
theorem readback (fr : Frame s v used)
    (low : s.stackSp.toNat ≤ m.toNat)
    (src : CancelCrossInput.Input u m r i ma rec)
    (after : Readback v post m r i ma rec debit left) :
    Readback s post m r i ma rec debit left := by
  have pos := src.pos
  have fit := src.fit
  have room := CancelCrossStage.room src
  have x : (slot m i+76).toNat = (slot m i).toNat+76 :=
    u64_add_ofNat_toNat_noWrap (k:=76) (by omega)
  have y : (r+116).toNat = r.toNat+116 := u64_add_ofNat_toNat_noWrap (k:=116) (by omega)
  exact ⟨after.released,after.count,
    after.generation.trans (wordKept fr (by omega) (by omega)),after.aggregate,
    after.margin,after.execution,after.nonce.trans (wordKept fr (by omega) (by omega))⟩

end Program.CancelTogetherRead
