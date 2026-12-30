import BankActiveInput
import CollectCall

namespace Program.BankCounterFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerScratch OwnerEvents GovernInput ActivateCounterKey
variable {s t : SvmState} {mp acc pid : Ptr}

/-! A successful fee-counter lookup writes its key and bump inside
the reserved 104 bytes. No account content or address validity is assumed. -/
theorem setup (room : 104 ≤ s.stackSp.toNat) (m a : Ptr) :
    Frame s (args s m a) 104 := by
  let b := buf s
  have top : b.toNat+104 = s.stackSp.toNat := by
    rw [show b = s.stackSp-104 from rfl,u64_sub_toNat_noWrap (by exact room),
      show (104:Ptr).toNat = 104 by rfl]
    omega
  have start : Below s {s with stackSp := b} b := ⟨rfl,fun _ _ => rfl⟩
  have first := writeWord start 48 0x6e756f635f656566 (by change b.toNat+48+8 ≤ _;omega)
  have name := RegisterLookup.writeFour first 56 0x726574 (by change b.toNat+56+4 ≤ _;omega)
  have f := writePair name 0 (b+48) 11 (by change b.toNat+0+16 ≤ _;omega)
  have g := writePair f 16 (AccountView.keyPtr m) 32 (by change b.toNat+16+16 ≤ _;omega)
  have last := writePair g 32 (AccountView.dataPtr a+10) 1 (by change b.toNat+32+16 ≤ _;omega)
  exact ⟨top,last.keep,rfl⟩

theorem returned (room : 104 ≤ s.stackSp.toNat)
    (ok : search s mp acc pid = .ok 0 t) : Frame s t 104 := by
  have fr := setup room mp acc
  have level : (buf s).toNat+104 = s.stackSp.toNat := fr.level
  have hi := s.stackSp.toNat_lt
  have addr : (buf s+64).toNat = (buf s).toNat+64 := u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  have bump : (buf s+96).toNat = (buf s).toNat+96 := u64_add_ofNat_toNat_noWrap (k := 96) (by omega)
  unfold search at ok
  refine ⟨?_,?_,(CollectCall.quiet ok).trans fr.trace⟩
  · rw [tryFindProgramAddress_preservesStackSp _ _ _ _ _ _ _ _ ok]
    exact fr.level
  · intro j high
    exact (CollectCall.preserved ok (by omega) j (by omega) (by omega)).trans (fr.keep j high)

end Program.BankCounterFrame
