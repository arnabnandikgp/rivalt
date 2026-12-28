import OwnerRead

/-! The two-account branch handles delegation and margin retirement.
Keep the actual instruction length in the program address offset. -/
namespace Program.OwnerPair
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire
open OwnerEntry OwnerAdmission OwnerImage

abbrev message (p : Ptr) (xs : List SerializedAccSpec) := afterAccsPtr p xs + 8
abbrev program (p : Ptr) (xs : List SerializedAccSpec) (len : UInt64) := message p xs + len

def retire (m : Ptr) : SolanaM Unit := do
  Owner.clear m
  SolanaM.require ((← loadU8 m 79) == 0 && (← loadU64 m 83) == 0 &&
    (← loadU16 m 99) == 0) 6012
  Owner.bump m 101
  storeU8 m 82 1
  return ()

def select (m ix len : Ptr) : SolanaM Unit := do
  if len == 49 then
    Owner.check ((← loadU64 ix 0) == 0xb580eb6c4c2e1ef2)
    Owner.delegate m ix
    return ()
  Owner.check (len == 8)
  Owner.check ((← loadU64 ix 0) == 0x65c98451b3bd65eb)
  retire m

theorem route {s : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s p xs len) (count : xs.length = 2)
    (owner : s.mem (signer p xs) = ABI.nonDupMarker)
    (signed : s.readU8 (signer p xs + ABI.accIsSignerOffset) ≠ 0) :
    Owner.entry p s =
      match Owner.requireMargin (signer p xs) (acc p xs) (program p xs len) 6005 s with
      | .err code u => .err code u
      | .ok _ u => select (parent p xs) (message p xs) len u := by
  have num : Input.numAccounts p s = .ok 2 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := hv.parse2_valid (by omega)
  have unique := (requireNonDup_ok_iff _ Err.invalidAccountData s s).mpr ⟨owner,rfl⟩
  have auth := (requireSigner_ok_iff _ Err.missingRequiredSignature s s).mpr ⟨signed,rfl⟩
  simp only [Owner.entry,Bind.bind,SolanaM.bind,num,beq_self_eq_true,ite_true,parse,
    signer,acc,program,message,parent] at *
  rw [unique]
  simp only [auth]
  cases Owner.requireMargin (accPtr p xs 0) (accPtr p xs 1) (afterAccsPtr p xs+8+len) 6005 s <;> rfl

theorem closeStep (s : SvmState) (m ix : Ptr)
    (tag : s.readU64 ix = 0x65c98451b3bd65eb) :
    select m ix 8 s = retire m s := by
  simp only [select,show ((8 : UInt64) == 49) = false by decide, Bool.false_eq_true,ite_false,
    Bind.bind,SolanaM.bind,Owner.check,SolanaM.require,beq_self_eq_true,ite_true,
    SolanaM.pure,loadU64,rawLoadU64,UInt64.add_zero,tag]

theorem delegateStep (s : SvmState) (m ix : Ptr)
    (tag : s.readU64 ix = 0xb580eb6c4c2e1ef2) :
    select m ix 49 s = Owner.delegate m ix s := by
  simp only [select,Bind.bind,SolanaM.bind,Owner.check,SolanaM.require,beq_self_eq_true,ite_true,
    SolanaM.pure,loadU64,rawLoadU64,UInt64.add_zero,tag]
  cases Owner.delegate m ix s <;> rfl

structure Linked (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (r : Runtime) (o m : Raw) (len : Ptr) (data : Bytes) : Prop where
  serialized : ValidSerializedInput s p xs len
  count : xs.length = 2
  length : data.length = len.toNat
  ix : BytesAt s (message p xs) data
  size : m.data.length = 1698
  margin : BytesAt s (parent p xs) m.data
  space : 104 ≤ s.stackSp.toNat
  aboveM : s.stackSp.toNat ≤ (parent p xs).toNat
  aboveIx : s.stackSp.toNat ≤ (message p xs).toNat
  owner : s.mem (signer p xs) = ABI.nonDupMarker
  signed : s.readU8 (signer p xs+ABI.accIsSignerOffset) ≠ 0 ↔ o.signer = true
  writable : s.readU8 (acc p xs+ABI.accIsWritableOffset) ≠ 0 ↔ m.account.writable = true
  clearing : Address.Stored s (program p xs len) r.clearing
  key : AccountImage.KeyAt s (AccountView.keyPtr (signer p xs)) o.account.key
  ma : Meta s (acc p xs) m
  address : r.derive (parentSeed o m) (byte m 9) =
    Address.margin s (signer p xs) (acc p xs) (program p xs len)

structure Initialized (r : Runtime) (o m : Raw) : Prop where
  signed : o.signer = true
  writable : m.account.writable = true
  program : m.account.program = r.clearing
  tag : m.data.take 8 = [152,17,142,195,80,196,161,48]
  owner : key m 42 = o.account.key
  margin : r.derive (parentSeed o m) (byte m 9) = some m.account.key
  count : read m.data 150 4 ≤ 16

theorem header {s : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m : Raw} {data : Bytes}
    (link : Linked s p xs r o m len data) (init : Initialized r o m) :
    Authorized s (signer p xs) (acc p xs) (program p xs len) := by
  have size := link.size
  have prog : AccountImage.KeyAt s (AccountView.ownerPtr (acc p xs)) m.account.program :=
    link.ma.program.bytes.data
  have id : AccountImage.KeyAt s (program p xs len) r.clearing := link.clearing.bytes.data
  exact ⟨link.ma.marker,link.writable.mpr init.writable,
    (AccountImage.keyEq prog id).mpr init.program,readLength link.ma 1698 size,
    (AccountImage.tagEq link.margin (by omega) 0x30a1c450c38e1198).mpr init.tag,
    (AccountImage.keyEq (AccountImage.asKey link.margin 42 (by omega)) link.key).mpr init.owner⟩

structure Ready (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (m : Raw) (data : Bytes) : Prop where
  margin : BytesAt t (parent p xs) m.data
  ix : BytesAt t (message p xs) data
  above : OwnerScratch.Below s t (s.stackSp-104)
  trace : OwnerEvents.traceOf t = OwnerEvents.traceOf s
  level : t.stackSp.toNat + 104 = s.stackSp.toNat

theorem prepared {s : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m : Raw} {data : Bytes}
    (link : Linked s p xs r o m len data) (init : Initialized r o m) :
    ∃ t, Ready s t p xs m data ∧
      Owner.entry p s = if Venue.Owner.margin r o m then select (parent p xs) (message p xs) len t
        else .err 6005 t := by
  have addr := (Address.marginCheck s (signer p xs) (acc p xs) (program p xs len) _
    link.ma.address link.space).mpr (link.address.symm.trans init.margin)
  obtain ⟨t,margin⟩ := addr
  have frame := OwnerScratch.marginFrame s t _ _ _ link.space margin
  have ma := OwnerScratch.keepInput link.margin link.aboveM frame
  have ins := OwnerScratch.keepInput link.ix link.aboveIx frame
  have sp : t.stackSp.toNat + 104 = s.stackSp.toNat := by
    rw [frame.sp,u64_sub_toNat_noWrap (by exact link.space),show (104:UInt64).toNat = 104 by rfl]
    have := link.space
    omega
  have silent : OwnerEvents.traceOf t = OwnerEvents.traceOf s := by
    have mKey : OwnerScratch.checkKey (s.stackSp-104) 4 (program p xs len) 72
        (AccountView.keyPtr (acc p xs)) (OwnerScratch.marginArgs s (signer p xs) (acc p xs)) =
        .ok () t := margin
    rw [OwnerEvents.checkedAddress mKey]
    simp only [OwnerScratch.marginArgs,OwnerEvents.pairTrace,OwnerEvents.wordTrace]
    rfl
  refine ⟨t,⟨ma,ins,frame,silent,sp⟩,?_⟩
  have valid : Venue.Owner.margin r o m = true ↔ Live t (parent p xs) := by
    rw [OwnerAdmission.live ma link.size,OwnerContract.active_iff]
    simp only [OwnerContract.Active,init.signed,init.writable,init.program,link.size,init.tag,
      init.owner,← show parentSeed o m = Seed.margin o.account.key (UInt32.ofNat (read m.data 74 4))
        by rfl,init.margin,true_and,and_true]
  rw [route link.serialized link.count link.owner (link.signed.mpr init.signed)]
  split
  · next code u err =>
    have no : ¬Live t (parent p xs) := by
      intro yes
      rw [(marginCheck _ _ _ _ _ 6005).mpr ⟨header link init,margin,yes⟩] at err
      contradiction
    have known : Owner.requireMargin (signer p xs) (acc p xs) (program p xs len) 6005 s =
        .err 6005 t := by
      have start := (headerCheck _ _ _ _ _).mpr ⟨header link init,rfl⟩
      have bad : ¬(t.readU8 (parent p xs+8) = 7 ∧ t.readU8 (parent p xs+82) = 0) :=
        fun h => no ⟨h.1,h.2,UInt32.le_iff_toNat_le.mpr (by
          rw [(OwnerRead.margin ma link.size init.count).count]; exact init.count)⟩
      rw [marginParts]
      simp only [Bind.bind,SolanaM.bind,start,margin,marginLive,loadU8,rawLoadU8,
        SolanaM.require,Bool.and_eq_true,beq_iff_eq,bad,ite_false,SolanaM.fail]
    rw [known] at err
    cases err
    rw [ite_eq_right (mt valid.mp no)]
  · next _ u ok =>
    obtain ⟨_,actual,yes⟩ := (marginCheck ..).mp ok
    rw [margin] at actual
    cases actual
    rw [ite_eq_left (valid.mpr yes)]

end Program.OwnerPair
