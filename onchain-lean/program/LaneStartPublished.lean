import LaneStartAuthority
import LaneEndFind

namespace Program.LaneStartPublished
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck LaneStartWire
open AccountView (keyPtr dataPtr)
variable {s t u : SvmState} {r k ip b a pid n disc : Ptr} {reg market pos book price : Raw}
    {find : Find} {id : Key}

structure Image (s : SvmState) (p : Ptr) (a : Raw) : Prop where
  header : MakerHeader.Image s p a
  write : s.readU8 (p+ABI.accIsWritableOffset) ≠ 0 ↔ a.account.writable = true
  exec : s.readU8 (p+ABI.accIsExecutableOffset) ≠ 0 ↔ a.executable = true
  w : s.stackSp.toNat ≤ (p+ABI.accIsWritableOffset).toNat
  x : s.stackSp.toNat ≤ (p+ABI.accIsExecutableOffset).toNat

theorem later {used : Nat} (im : Image s a price) (fr : Frame s t used) : Image t a price := by
  have level := fr.level
  exact ⟨MakerHeader.later im.header fr,
    by rw [SvmState.readU8,fr.keep _ im.w];exact im.write,
    by rw [SvmState.readU8,fr.keep _ im.x];exact im.exec,
    Nat.le_trans (by omega) im.w,Nat.le_trans (by omega) im.x⟩

def Valid (x : Raw) (id : Key) (n disc : Ptr) : Prop :=
  x.account.writable = false ∧ x.executable = false ∧ x.account.program = id ∧
  x.data.length = n.toNat ∧ x.data.take 8 = encode 8 disc.toNat ∧ byte x 8 = 1

theorem header (im : Image s a price) (prog : AccountImage.KeyAt s pid id)
    (min : 9 ≤ n.toNat) (t : SvmState) :
    LaneStartAccess.published a pid n disc s = .ok () t ↔ Valid price id n disc ∧ t = s := by
  have h := im.header
  have fit := h.fit
  have len : price.data.length = (UInt64.ofNat price.data.length).toNat := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt fit]
  have width : UInt64.ofNat price.data.length = n ↔ price.data.length = n.toNat := by
    rw [← UInt64.toNat_inj,← len]
  have w : AccountView.isWritable a s = .ok price.account.writable s := by
    change SvmStep.ok (s.readU8 (a+ABI.accIsWritableOffset) != 0) s = _
    exact congrArg (fun b => SvmStep.ok b s) (Bool.eq_iff_iff.mpr (by simpa using im.write))
  have x : AccountView.isExecutable a s = .ok price.executable s := by
    change SvmStep.ok (s.readU8 (a+ABI.accIsExecutableOffset) != 0) s = _
    exact congrArg (fun b => SvmStep.ok b s) (Bool.eq_iff_iff.mpr (by simpa using im.exec))
  have orig : requireNonDup a 6014 s = .ok () s := by
    simp [requireNonDup_ok_iff,h.info.marker]
  rw [LaneStartAccess.published,MakerClock.bind orig,bind_ok_iff]
  simp only [OwnerContext.one,requireKeyEq_ok_iff,AccountImage.keyEq h.info.program.bytes.data prog]
  simp only [and_assoc,exists_and_left,exists_eq_left]
  rw [MakerClock.bind w,MakerClock.bind x]
  by_cases enough : price.data.length = n.toNat
  · have eq := AccountImage.tagEq h.bytes (by omega) disc
    have ver : s.mem (dataPtr a+8) = byte price 8 := AccountImage.asByte h.bytes 8 (by omega)
    simp [AccountView.dataLen,bind_ok_iff,require_ok_iff,Valid,
      OwnerAdmission.readLength h.info _ len,enough]
    grind
  · simp [AccountView.dataLen,bind_ok_iff,require_ok_iff,Valid,
      OwnerAdmission.readLength h.info _ len,width,enough]

end Program.LaneStartPublished
