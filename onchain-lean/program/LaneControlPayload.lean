import LaneControlPrefix
import CashPacket

namespace Program.LaneControlPayload
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MakerInitRule (part)
open LaneControlWire (payload)
open EventBuffer (Sized)
open GovernInput
variable {s t : SvmState} {q b : Ptr} {msg : Bytes}

theorem written (im : BytesAt s q msg) (len : 493 ≤ msg.length)
    (above : s.stackSp.toNat ≤ q.toNat) (top : b.toNat+488 = s.stackSp.toNat) :
    ∃ t, LaneControl.payload q b {s with stackSp := b} = .ok () t ∧
      BytesAt t b (payload msg) ∧ t.stackSp = b ∧ Frame s t 488 := by
  have bound := im.fits
  have high := s.stackSp.toNat_lt
  have x : (q+8).toNat = q.toNat+8 := u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
  have y : (q+24).toNat = q.toNat+24 := u64_add_ofNat_toNat_noWrap (k:=24) (by omega)
  have a : BytesAt s (q+8) (part msg 8 8) := FundChunk.part im 8 8 (by omega)
  have f : BytesAt s (q+24) (part msg 24 469) := FundChunk.part im 24 469 (by omega)
  have alen : (part msg 8 8).length = 8 := by simp [part];omega
  have flen : (part msg 24 469).length = 469 := by simp [part];omega
  have tag : MakerManageRule.selector.length = 8 := rfl
  have start := EventBuffer.startAt 488 s b (by omega)
  have selector : Sized 488 s (({s with stackSp := b} : SvmState).writeU64 (b+0)
      0x2458964f36838da8) b MakerManageRule.selector :=
    EventBuffer.wide start (b+0) 0x2458964f36838da8 rfl (by decide)
  obtain ⟨cp,mid⟩ := EventBuffer.copyAt selector a (by omega)
    (b+8) 8 rfl alen (by decide) (by decide)
  obtain ⟨rest,out⟩ := EventBuffer.copyAt mid f (by omega)
    (b+16) 469 (by rw [List.length_append,tag,alen];rfl) flen (by decide)
    (by rw [List.length_append,tag,alen];decide)
  have put : storeU64 b 0 0x2458964f36838da8 {s with stackSp := b} =
      .ok () (({s with stackSp := b} : SvmState).writeU64 (b+0) 0x2458964f36838da8) := rfl
  refine ⟨_,?_,⟨?_,out.bytes⟩,rfl,top,out.keeps,out.trace⟩
  · rw [LaneControl.payload,MakerClock.bind put,MakerClock.bind cp]
    exact rest
  · rw [payload,List.length_append,List.length_append,tag,alen,flen];omega

end Program.LaneControlPayload
