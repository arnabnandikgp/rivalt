import LaneEndUnique

namespace Program.LaneEndWitnessHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts LaneEndResidual GovernInput
open BankTable (descriptor record)
variable {p len q n seen fault : Ptr} {xs : List SerializedAccSpec} {i used num : Nat}
    (h : BankObserved.Input s p xs len) (frame : Frame s t used)
open AccountView (dataPtr)
variable {a pid size tag : Ptr} {k : Key} {row : Raw}

structure View (s : SvmState) (a : Ptr) (row : Raw) : Prop where
  image : MakerHeader.Image s a row
  exec : (s.readU8 (a+ABI.accIsExecutableOffset) != 0) = row.executable
  writable : (s.readU8 (a+ABI.accIsWritableOffset) != 0) = row.account.writable

theorem header (v : View s a row) (id : Address.Stored s pid k)
    (min : 8 ≤ size.toNat) (t : SvmState) (r : Ptr) :
    LaneEndResidual.read a pid size tag s = .ok r t ↔
      FirmPermitHeader.Valid row k size tag ∧ row.executable = false ∧ r = dataPtr a ∧ t = s := by
  have im := v.image
  have fit := im.fit
  have len : row.data.length = (UInt64.ofNat row.data.length).toNat := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt fit]
  have width : UInt64.ofNat row.data.length = size ↔ row.data.length = size.toNat := by
    rw [← UInt64.toNat_inj,← len]
  have exec : AccountView.isExecutable a s = .ok row.executable s := by
    rw [← v.exec];rfl
  by_cases enough : row.data.length = size.toNat
  · have eq := AccountImage.tagEq im.bytes (by omega) tag
    change (s.readU64 (dataPtr a) = tag ↔ _) at eq
    simp [-bind_pure_comp,LaneEndResidual.read,AccountView.dataLen,bind_ok_iff,requireKeyEq_ok_iff,
      require_ok_iff,OwnerContext.one,FirmPermitHeader.Valid,eq,exec,
      AccountImage.keyEq im.info.program.bytes.data id.bytes.data,
      OwnerAdmission.readLength im.info _ len,enough,and_assoc]
    grind
  · simp [LaneEndResidual.read,AccountView.dataLen,bind_ok_iff,requireKeyEq_ok_iff,
      require_ok_iff,OwnerContext.one,FirmPermitHeader.Valid,exec,
      OwnerAdmission.readLength im.info _ len,width,enough]

include h frame in
theorem account (hi : i < xs.length) (orig : (descriptor xs i).isDup = false) :
    View t (accPtr p xs i) (record s p xs i) := by
  have im := (BankSlot.setup h.wire h.low (BankTable.member hi) orig).1
  have above := im.info.above
  have high := h.low
  have data := im.high
  have sz : (record s p xs i).data.length < 2^64 := by
    rw [BankTable.size]
    exact UInt64.toNat_lt _
  have source : MakerHeader.Image s (accPtr p xs i) (record s p xs i) :=
    ⟨im.info,Nat.le_trans high data,im.data,sz⟩
  have bound := (BankLayout.slot h.wire (BankTable.member hi) orig).2.2.2.2
  have eh : (accPtr p xs i + ABI.accIsExecutableOffset).toNat = (accPtr p xs i).toNat+3 :=
    u64_add_ofNat_toNat_noWrap (k:=3) (by omega)
  refine ⟨MakerHeader.later source frame,?_,?_⟩
  · rw [SvmState.readU8,frame.keep _ (by omega),Bool.eq_iff_iff,bne_iff_ne]
    exact im.executable
  · rw [SvmState.readU8,frame.keep _ im.flag,Bool.eq_iff_iff,bne_iff_ne]
    exact im.writable

theorem error {c : Ptr} (err : LaneEndResidual.read a pid size tag s = .err c t) :
    c = 6004 ∧ t = s := by
  have cmp : pubkeyEq (AccountView.ownerPtr a) pid s =
      .ok (decide (readPubkey s (AccountView.ownerPtr a) = readPubkey s pid)) s :=
    (pubkeyEq_ok_iff ..).mpr ⟨rfl,rfl⟩
  simp only [LaneEndResidual.read,requireKeyEq,GovernRole.assoc,MakerClock.bind cmp] at err
  simp only [Bind.bind,SolanaM.bind,SolanaM.require,SolanaM.pure,
    AccountView.dataLen,AccountView.isExecutable,rawLoadU8,rawLoadU64,loadU64,Pure.pure] at err
  by_cases first : decide (readPubkey s (AccountView.ownerPtr a) = readPubkey s pid) = true
  · rw [ite_eq_left first] at err
    simp only [SolanaM.pure] at err
    by_cases next : (!(s.readU8 (a+ABI.accIsExecutableOffset) != 0) &&
        s.readU64 (a+ABI.accDataLenOffset) == size) = true
    · rw [ite_eq_left next] at err
      simp only [SolanaM.pure] at err
      by_cases last : (s.readU64 (dataPtr a+0) == tag) = true
      · rw [ite_eq_left last] at err;cases err
      · rw [ite_eq_right last] at err;cases err;exact ⟨rfl,rfl⟩
    · rw [ite_eq_right next] at err;cases err;exact ⟨rfl,rfl⟩
  · rw [ite_eq_right first] at err;cases err;exact ⟨rfl,rfl⟩

theorem denied (v : View s a row) (id : Address.Stored s pid k) (min : 8 ≤ size.toNat)
    (no : ¬(FirmPermitHeader.Valid row k size tag ∧ row.executable = false)) :
    LaneEndResidual.read a pid size tag s = .err 6004 s := by
  cases e : LaneEndResidual.read a pid size tag s with
  | err c post =>
    obtain ⟨rfl,rfl⟩ := error e
    rfl
  | ok q post =>
    have h := (header v id min _ _).mp e
    exact (no ⟨h.1,h.2.1⟩).elim

end Program.LaneEndWitnessHeader
