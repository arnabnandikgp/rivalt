import OwnerMargin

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

abbrev Initialized := OwnerMargin.Initialized

theorem view {s : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m : Raw} {data : Bytes} (link : Linked s p xs r o m len data) :
    OwnerMargin.View s (signer p xs) (acc p xs) (program p xs len) r o m :=
  ⟨link.size,link.margin,link.space,link.aboveM,link.writable,link.clearing,link.key,link.ma,link.address⟩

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
  obtain ⟨t,ready,_,step⟩ := OwnerMargin.prepared (view link) init 6005
  have ix := OwnerScratch.keepInput link.ix link.aboveIx ready.above
  refine ⟨t,⟨ready.margin,ix,ready.above,ready.trace,ready.level⟩,?_⟩
  rw [route link.serialized link.count link.owner (link.signed.mpr init.signed),step]
  cases Venue.Owner.margin r o m <;> rfl

end Program.OwnerPair
