import CreateRent

namespace Program.CreateFresh
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts AccountImage

/-! Relate the two hard-coded keys to host keys via the actual
little-endian account bytes. No key equality is assumed. -/

theorem literal {s : SvmState} {p : Ptr} {k : Key} (a : KeyAt s p k)
    (v : Pubkey) (x : Key) (repr : pub v = encode 32 x.toNat) :
    readPubkey s p = v ↔ k = x := by
  rw [← samePub,unique (by simp [pub,width]) (pubAt s p) a,repr]
  refine ⟨fun h => ?_,fun h => by rw [h]⟩
  have z := congrArg decode h
  rw [roundTrip _ _ k.isLt,roundTrip _ _ x.isLt] at z
  exact BitVec.eq_of_toNat_eq z

theorem system {s t : SvmState} {p : Ptr} {k : Key}
    (a : KeyAt s (AccountView.keyPtr p) k) :
    CPI.checkSystemProg p s = .ok () t ↔ k = 0 ∧ t = s := by
  rw [← literal a ⟨0,0,0,0⟩ 0 (by decide)]
  constructor
  · intro ok
    obtain ⟨rfl,w,x,y,z⟩ := CPI.checkSystemProg_sound _ _ _ ok
    simp [readPubkey,show t.readU64 (AccountView.keyPtr p) = 0 by simpa using w,x,y,z]
  · rintro ⟨key,rfl⟩
    simp only [readPubkey,Pubkey.mk.injEq] at key
    obtain ⟨w,x,y,z⟩ := key
    simp [CPI.checkSystemProg,bind_ok_iff,require_ok_iff,w,x,y,z,and_assoc]

theorem governance {s t : SvmState} {p : Ptr} {k : Key} (a : KeyAt s p k) :
    Create.localKey p s = .ok () t ↔ k = Creation.localGov ∧ t = s := by
  rw [← literal a ⟨0x97fb142e86b23b99,0x2413cf0fe8566fa9,0x9df63028cdc6fb69,
    0xcdcdec83e460f63b⟩ Creation.localGov (by decide)]
  simp [Create.localKey,bind_ok_iff,require_ok_iff,readPubkey,and_assoc]

/-! Only the input representation and the nonduplicate form are fixed.
Both signer and writable privileges, the destination state and the
system program's identity and executable flag are tested by the code. -/

structure Linked (s : SvmState) (g d p : Ptr) (gov dst sys : Raw) (balance : UInt64) : Prop where
  payer : OwnerAdmission.Meta s g gov
  dest : OwnerAdmission.Meta s d dst
  program : OwnerAdmission.Meta s p sys
  signed : s.readU8 (g+ABI.accIsSignerOffset) ≠ 0 ↔ gov.signer = true
  debit : s.readU8 (g+ABI.accIsWritableOffset) ≠ 0 ↔ gov.account.writable = true
  credit : s.readU8 (d+ABI.accIsWritableOffset) ≠ 0 ↔ dst.account.writable = true
  executable : s.readU8 (p+ABI.accIsExecutableOffset) ≠ 0 ↔ sys.executable = true
  target : s.readU8 (d+ABI.accIsExecutableOffset) ≠ 0 ↔ dst.executable = true
  funds : s.readU64 (d+ABI.accLamportsOffset) = balance
  size : dst.data.length < 2^64

def Ready (gov dst sys : Raw) (balance : UInt64) : Prop :=
  Creation.payer gov sys ∧ dst.account.writable ∧ dst.account.program = 0 ∧
  balance = 0 ∧ dst.data = [] ∧ dst.executable = false

theorem fresh {s t : SvmState} {g d p : Ptr} {gov dst sys : Raw} {balance : UInt64}
    (x : Linked s g d p gov dst sys balance) :
    Create.fresh g d p s = .ok () t ↔ Ready gov dst sys balance ∧ t = s := by
  have addr : KeyAt s (AccountView.keyPtr p) sys.account.key := x.program.address.bytes.data
  have own : KeyAt s (AccountView.ownerPtr d) dst.account.program := x.dest.program.bytes.data
  have len := OwnerAdmission.readLength x.dest (UInt64.ofNat dst.data.length)
    (by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt x.size])
  have empty : s.readU64 (d+ABI.accDataLenOffset) = 0 ↔ dst.data = [] := by
    rw [len,← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt x.size]
    simp
  have reject : s.readU8 (d+ABI.accIsExecutableOffset) = 0 ↔ dst.executable = false := by
    simpa using not_congr x.target
  simp [Create.fresh,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,requireSigner_ok_iff,
    requireWritable_ok_iff,Owner.check,require_ok_iff,system addr,AccountView.isExecutable,
    requireKeyEq_ok_iff,AccountView.lamports,AccountView.dataLen,
    x.payer.marker,x.dest.marker,x.program.marker,x.funds,keyEq own addr,empty,
    Ready,Creation.payer,and_assoc]
  constructor
  · rintro ⟨a,b,c,z,ex,h,l,m,n,r⟩
    exact ⟨x.signed.mp a,x.debit.mp b,z,x.executable.mp ex,x.credit.mp c,h.trans z,l,m,reject.mp n,r⟩
  · rintro ⟨a,b,z,ex,c,h,l,m,n,r⟩
    exact ⟨x.signed.mpr a,x.debit.mpr b,x.credit.mpr c,z,x.executable.mpr ex,h.trans z.symm,l,m,
      reject.mpr n,r⟩

end Program.CreateFresh
