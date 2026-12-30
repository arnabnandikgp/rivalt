import BankActivationCodes

namespace Program.BankFeedFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerScratch OwnerEvents GovernInput ObserveFeed
variable {s t : SvmState} {mp feed : Ptr}

/-! Check the actual feed lookup including its bump byte, independently
of which address the service returned. -/
theorem setup (room : 96 ≤ s.stackSp.toNat) (m a : Ptr) :
    Frame s (args s m a) 96 := by
  let b := buf s
  have top : b.toNat+96 = s.stackSp.toNat := by
    rw [show b = s.stackSp-96 from rfl,u64_sub_toNat_noWrap (by exact room),
      show (96:Ptr).toNat = 96 by rfl]
    omega
  have start : Below s {s with stackSp := b} b := ⟨rfl,fun _ _ => rfl⟩
  have name := RegisterLookup.writeFour start 48 0x6b72616d (by change b.toNat+48+4 ≤ _;omega)
  have f := writePair name 0 (b+48) 4 (by change b.toNat+0+16 ≤ _;omega)
  have g := writePair f 16 (AccountView.dataPtr a+10) 32 (by change b.toNat+16+16 ≤ _;omega)
  have last := writePair g 32 (m+42) 4 (by change b.toNat+32+16 ≤ _;omega)
  exact ⟨top,last.keep,rfl⟩

theorem returned (room : 96 ≤ s.stackSp.toNat)
    (ok : search s mp feed = .ok 0 t) : Frame s t 96 := by
  have fr := setup room mp feed
  have level : (buf s).toNat+96 = s.stackSp.toNat := fr.level
  have hi := s.stackSp.toNat_lt
  have addr : (buf s+56).toNat = (buf s).toNat+56 := u64_add_ofNat_toNat_noWrap (k := 56) (by omega)
  have bump : (buf s+88).toNat = (buf s).toNat+88 := u64_add_ofNat_toNat_noWrap (k := 88) (by omega)
  unfold search at ok
  refine ⟨?_,?_,(CollectCall.quiet ok).trans fr.trace⟩
  · rw [tryFindProgramAddress_preservesStackSp _ _ _ _ _ _ _ _ ok]
    exact fr.level
  · intro j high
    exact (CollectCall.preserved ok (by omega) j (by omega) (by omega)).trans (fr.keep j high)

end Program.BankFeedFrame
