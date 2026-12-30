import LaneControlEqual

namespace Program.LaneControlPublished
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MakerDynamic (data name)
open GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
open MakerInitRule (part)
open LaneControlWire (payload)
variable {s t u v : SvmState} {r l b q : Ptr} {reg lane book : Raw} {msg : Bytes}

theorem publication (hr : MakerHeader.Image s r reg) (hl : MakerHeader.Image s l lane)
    (im : LaneStartPublished.Image s b book)
    (rs : reg.data.length = 215) (ls : lane.data.length = 191)
    (size : 619 ≤ book.data.length) (t : SvmState) :
    LaneControl.publication r l b s = .ok () t ↔ LaneControlBook.linked reg lane book ∧ t = s := by
  have hb := im.header
  have fit := hb.fit
  have len : book.data.length = (UInt64.ofNat book.data.length).toNat := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt fit]
  have width : UInt64.ofNat book.data.length = 619 ↔ book.data.length = 619 := by
    rw [← UInt64.toNat_inj,←len];rfl
  have w : AccountView.isWritable b s = .ok book.account.writable s := by
    change SvmStep.ok (s.readU8 (b+ABI.accIsWritableOffset) != 0) s = _
    exact congrArg (fun x => SvmStep.ok x s) (Bool.eq_iff_iff.mpr (by simpa using im.write))
  have x : AccountView.isExecutable b s = .ok book.executable s := by
    change SvmStep.ok (s.readU8 (b+ABI.accIsExecutableOffset) != 0) s = _
    exact congrArg (fun x => SvmStep.ok x s) (Bool.eq_iff_iff.mpr (by simpa using im.exec))
  have a : AccountImage.KeyAt s (dataPtr l+78) (key lane 78) := AccountImage.asKey hl.bytes 78 (by omega)
  have p : AccountImage.KeyAt s (dataPtr r+110) (key reg 110) := AccountImage.asKey hr.bytes 110 (by omega)
  have ow : AccountImage.KeyAt s (dataPtr b+10) (key book 10) := AccountImage.asKey hb.bytes 10 (by omega)
  have who : AccountImage.KeyAt s (dataPtr r+46) (key reg 46) := AccountImage.asKey hr.bytes 46 (by omega)
  have dom : AccountImage.KeyAt s (dataPtr b+42) (key book 42) := AccountImage.asKey hb.bytes 42 (by omega)
  have asset : AccountImage.KeyAt s (dataPtr r+14) (key reg 14) := AccountImage.asKey hr.bytes 14 (by omega)
  have cap : AccountImage.KeyAt s (dataPtr b+106) (key book 106) := AccountImage.asKey hb.bytes 106 (by omega)
  have pos : AccountImage.KeyAt s (dataPtr l+46) (key lane 46) := AccountImage.asKey hl.bytes 46 (by omega)
  have idMatch : s.readU32 (dataPtr b+138) = s.readU32 (dataPtr r+10) ↔
      read book.data 138 4 = read reg.data 10 4 := by
    have left : (s.readU32 (dataPtr b+138)).toNat = read book.data 138 4 := read32 hb.bytes 138 (by omega)
    have right : (s.readU32 (dataPtr r+10)).toNat = read reg.data 10 4 := read32 hr.bytes 10 (by omega)
    rw [← UInt32.toNat_inj,left,right]
  have tag : s.readU64 (dataPtr b) = 0xde553e5b23792279 ↔
      book.data.take 8 = MakerRule.bookTag := AccountImage.tagEq hb.bytes (by omega) _
  have ver : s.mem (dataPtr b+8) = byte book 8 := AccountImage.asByte hb.bytes 8 (by omega)
  have lenEq : AccountView.dataLen b s = .ok (UInt64.ofNat book.data.length) s := by
    simp [AccountView.dataLen,OwnerAdmission.readLength hb.info _ len]
  simp only [LaneControl.publication,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
    require_ok_iff,AccountImage.keyEq hb.info.address.bytes.data a,
    AccountImage.keyEq hb.info.program.bytes.data p,exists_and_left,exists_eq_left,exists_eq_left',
    w,x,lenEq,SvmStep.ok.injEq,loadU8,rawLoadU8,SvmState.readU8,loadU32,rawLoadU32,loadU64,rawLoadU64,UInt64.add_zero,
    Bool.and_eq_true,beq_iff_eq,AccountImage.keyEq ow who,AccountImage.keyEq dom asset,
    AccountImage.keyEq cap pos,LaneControlBook.linked,ver,width,tag,idMatch,and_assoc]
  grind

end Program.LaneControlPublished
