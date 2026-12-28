import OwnerRead

namespace Program.OwnerMargin
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerEntry OwnerAdmission OwnerImage

structure View (s : SvmState) (owner ma pid : Ptr) (r : Runtime) (o m : Raw) : Prop where
  size : m.data.length = 1698
  margin : BytesAt s (AccountView.dataPtr ma) m.data
  space : 104 ≤ s.stackSp.toNat
  aboveM : s.stackSp.toNat ≤ (AccountView.dataPtr ma).toNat
  writable : s.readU8 (ma+ABI.accIsWritableOffset) ≠ 0 ↔ m.account.writable = true
  clearing : Address.Stored s pid r.clearing
  key : AccountImage.KeyAt s (AccountView.keyPtr owner) o.account.key
  info : Meta s ma m
  address : r.derive (parentSeed o m) (byte m 9) =
    Address.margin s owner ma pid

structure Initialized (r : Runtime) (o m : Raw) : Prop where
  signed : o.signer = true
  writable : m.account.writable = true
  program : m.account.program = r.clearing
  tag : m.data.take 8 = [152,17,142,195,80,196,161,48]
  owner : key m 42 = o.account.key
  margin : r.derive (parentSeed o m) (byte m 9) = some m.account.key
  count : read m.data 150 4 ≤ 16

theorem header {s : SvmState} {owner ma pid : Ptr} {r : Runtime} {o m : Raw}
    (link : View s owner ma pid r o m) (init : Initialized r o m) :
    Authorized s owner ma pid := by
  have size := link.size
  have prog : AccountImage.KeyAt s (AccountView.ownerPtr ma) m.account.program :=
    link.info.program.bytes.data
  have id : AccountImage.KeyAt s pid r.clearing := link.clearing.bytes.data
  exact ⟨link.info.marker,link.writable.mpr init.writable,
    (AccountImage.keyEq prog id).mpr init.program,readLength link.info 1698 size,
    (AccountImage.tagEq link.margin (by omega) 0x30a1c450c38e1198).mpr init.tag,
    (AccountImage.keyEq (AccountImage.asKey link.margin 42 (by omega)) link.key).mpr init.owner⟩

structure Ready (s t : SvmState) (ma : Ptr) (m : Raw) : Prop where
  margin : BytesAt t (AccountView.dataPtr ma) m.data
  above : OwnerScratch.Below s t (s.stackSp-104)
  trace : OwnerEvents.traceOf t = OwnerEvents.traceOf s
  level : t.stackSp.toNat + 104 = s.stackSp.toNat

theorem prepared {s : SvmState} {owner ma pid : Ptr} {r : Runtime} {o m : Raw}
    (link : View s owner ma pid r o m) (init : Initialized r o m) (fault : Ptr) :
    ∃ t, Ready s t ma m ∧ marginAddress owner ma pid s = .ok () t ∧
      Owner.requireMargin owner ma pid fault s =
        if Venue.Owner.margin r o m then .ok () t else .err fault t := by
  have addr := (Address.marginCheck s owner ma pid _
    link.info.address link.space).mpr (link.address.symm.trans init.margin)
  obtain ⟨t,margin⟩ := addr
  have frame := OwnerScratch.marginFrame s t _ _ _ link.space margin
  have image := OwnerScratch.keepInput link.margin link.aboveM frame
  have sp : t.stackSp.toNat + 104 = s.stackSp.toNat := by
    rw [frame.sp,u64_sub_toNat_noWrap (by exact link.space),show (104:UInt64).toNat = 104 by rfl]
    have := link.space
    omega
  have silent : OwnerEvents.traceOf t = OwnerEvents.traceOf s := by
    have mKey : OwnerScratch.checkKey (s.stackSp-104) 4 pid 72
        (AccountView.keyPtr ma) (OwnerScratch.marginArgs s owner ma) =
        .ok () t := margin
    rw [OwnerEvents.checkedAddress mKey]
    simp only [OwnerScratch.marginArgs,OwnerEvents.pairTrace,OwnerEvents.wordTrace]
    rfl
  refine ⟨t,⟨image,frame,silent,sp⟩,margin,?_⟩
  have valid : Venue.Owner.margin r o m = true ↔ Live t (AccountView.dataPtr ma) := by
    rw [OwnerAdmission.live image link.size,OwnerContract.active_iff]
    simp only [OwnerContract.Active,init.signed,init.writable,init.program,link.size,init.tag,
      init.owner,← show parentSeed o m = Seed.margin o.account.key (UInt32.ofNat (read m.data 74 4))
        by rfl,init.margin,true_and,and_true]

  by_cases h : Venue.Owner.margin r o m = true
  · rw [ite_eq_left h]
    exact (marginCheck ..).mpr ⟨header link init,margin,valid.mp h⟩
  rw [ite_eq_right h]
  have no := mt valid.mpr h
  have start := (headerCheck _ _ _ _ _).mpr ⟨header link init,rfl⟩
  have bad : ¬(t.readU8 (AccountView.dataPtr ma+8) = 7 ∧
      t.readU8 (AccountView.dataPtr ma+82) = 0) :=
    fun h => no ⟨h.1,h.2,UInt32.le_iff_toNat_le.mpr (by
      rw [(OwnerRead.margin image link.size init.count).count]; exact init.count)⟩
  rw [marginParts]
  simp only [Bind.bind,SolanaM.bind,start,margin,marginLive,loadU8,rawLoadU8,
    SolanaM.require,Bool.and_eq_true,beq_iff_eq,bad,ite_false,SolanaM.fail]

theorem initialized {s t : SvmState} {owner ma pid fault : Ptr} {r : Runtime} {o m : Raw}
    (link : View s owner ma pid r o m) (signed : o.signer = true)
    (active : Owner.requireMargin owner ma pid fault s = .ok () t) : Initialized r o m := by
  obtain ⟨auth,addr,live⟩ := (marginCheck ..).mp active
  obtain ⟨_,writable,program,_,disc,ownerKey⟩ := auth
  have size := link.size
  have id : AccountImage.KeyAt s pid r.clearing := link.clearing.bytes.data
  have prog : AccountImage.KeyAt s (AccountView.ownerPtr ma) m.account.program :=
    link.info.program.bytes.data
  have image := OwnerScratch.keepInput link.margin link.aboveM
    (OwnerScratch.marginFrame s t _ _ _ link.space addr)
  refine ⟨signed,link.writable.mp writable,(AccountImage.keyEq prog id).mp program,
    (AccountImage.tagEq link.margin (by omega) 0x30a1c450c38e1198).mp disc,
    (AccountImage.keyEq (AccountImage.asKey link.margin 42 (by omega)) link.key).mp ownerKey,?_,
    ((OwnerAdmission.live image link.size).mp live).2.2⟩
  rw [link.address]
  exact (Address.marginCheck _ _ _ _ _ link.info.address link.space).mp ⟨t,addr⟩

end Program.OwnerMargin
