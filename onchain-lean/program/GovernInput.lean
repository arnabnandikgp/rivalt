import GovernRoute

namespace Program.GovernInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents
open OwnerAdmission (Meta storedAfter metaAfter)

/-! Governance views pin the metadata supplied by the serialized input.
They do not require signature, ownership, version or a successful
lookup. An accepted check must establish those facts. -/

structure Image (s : SvmState) (p : Ptr) (a : Raw) : Prop where
  info : Meta s p a
  above : s.stackSp.toNat ≤ (AccountView.dataPtr p).toNat
  bytes : BytesAt s (AccountView.dataPtr p) a.data
  writable : s.readU8 (p+ABI.accIsWritableOffset) ≠ 0 ↔ a.account.writable = true
  flag : s.stackSp.toNat ≤ (p+ABI.accIsWritableOffset).toNat
  dataAccount : a.executable = false

structure Frame (s t : SvmState) (used : Nat) : Prop where
  level : t.stackSp.toNat + used = s.stackSp.toNat
  keep : ∀ x : Ptr, s.stackSp.toNat ≤ x.toNat → t.mem x = s.mem x
  trace : traceOf t = traceOf s

theorem compose {s t u : SvmState} {a b : Nat} (x : Frame s t a) (y : Frame t u b) :
    Frame s u (a+b) := by
  have one := x.level
  have two := y.level
  exact ⟨by omega,fun k h => (y.keep _ (by omega)).trans (x.keep k h),y.trace.trans x.trace⟩

theorem below {s t : SvmState} {used : Nat} (x : Frame s t used) : Below s t t.stackSp :=
  ⟨rfl,x.keep⟩

theorem keyAfter {s t : SvmState} {used : Nat} {p : Ptr} {k : Key}
    (h : Address.Stored s p k) (x : Frame s t used) : Address.Stored t p k :=
  storedAfter h (below x) (by have := x.level;omega)

theorem after {s t : SvmState} {p : Ptr} {used : Nat} {a : Raw}
    (h : Image s p a) (x : Frame s t used) : Image t p a := by
  have le : t.stackSp.toNat ≤ s.stackSp.toNat := by have := x.level;omega
  exact ⟨metaAfter h.info (below x) le,Nat.le_trans le h.above,
    keepInput h.bytes h.above (below x),by rw [SvmState.readU8,x.keep _ h.flag];exact h.writable,
    Nat.le_trans le h.flag,h.dataAccount⟩

def Header (e : Env) (a : Raw) (n tag : Ptr) : Prop :=
  a.account.program = e.runtime.clearing ∧ a.executable = false ∧
    a.data.length = n.toNat ∧ a.data.take 8 = encode 8 tag.toNat ∧ byte a 8 = 7

theorem record {s t : SvmState} {p pid : Ptr} {a : Raw} {e : Env}
    (im : Image s p a) (id : Address.Stored s pid e.runtime.clearing)
    (n tag : Ptr) (size : a.data.length = n.toNat) (room : 9 ≤ a.data.length) (code : UInt64 := 6004) :
    Govern.record p pid n tag code s = .ok () t ↔ Header e a n tag ∧ t = s := by
  have own : AccountImage.KeyAt s (AccountView.ownerPtr p) a.account.program :=
    im.info.program.bytes.data
  have prog : AccountImage.KeyAt s pid e.runtime.clearing := id.bytes.data
  have b : s.mem (AccountView.dataPtr p+8) = byte a 8 := AccountImage.asByte im.bytes 8 room
  simp [Govern.record,Owner.check,AccountView.dataLen,bind_ok_iff,requireNonDup_ok_iff,
    requireKeyEq_ok_iff,require_ok_iff,OwnerContext.one,Header,im.info.marker,im.dataAccount,
    AccountImage.keyEq own prog,OwnerAdmission.readLength im.info n size,size,
    AccountImage.tagEq im.bytes (by omega) tag,b,and_assoc]

theorem linked {s : SvmState} {p q : Ptr} {a : Raw} {k : Key} (im : Image s p a)
    (h : Address.Stored s q k) (n : Nat) (fits : n+32 ≤ a.data.length) :
    readPubkey s (AccountView.dataPtr p+UInt64.ofNat n) = readPubkey s q ↔ key a n = k :=
  AccountImage.keyEq (AccountImage.asKey im.bytes n fits) h.bytes.data

theorem lookup {s t : SvmState} {p pid buf n off : Ptr} {a : Raw}
    (pre : Below s t buf) (acct : Image s p a)
    (room : buf.toNat+off.toNat+32 ≤ s.stackSp.toNat) :
    (∃ u, Govern.checkAddress p pid buf n (buf+off) t = .ok () u) ↔
      Address.result (createProgramAddress buf n pid (buf+off) t) (buf+off) = some a.account.key :=
  Address.check pre n pid off _ _ acct.info.address room

theorem kept {s t u : SvmState} {p pid buf n off : Ptr} (pre : Below s t buf)
    (room : buf.toNat+off.toNat+32 ≤ s.stackSp.toNat)
    (silent : traceOf t = traceOf s)
    (ok : Govern.checkAddress p pid buf n (buf+off) t = .ok () u) :
    Below s u buf ∧ traceOf u = traceOf s := by
  have key : checkKey buf n pid off (AccountView.keyPtr p) t = .ok () u := ok
  exact ⟨checkKeyKeep pre n pid off _ room u key,(checkedAddress key).trans silent⟩

theorem version {s : SvmState} {p pid : Ptr} {a : Raw} {e : Env}
    (im : Image s p a) (id : Address.Stored s pid e.runtime.clearing)
    (n tag code : Ptr) (size : a.data.length = n.toNat) (room : 9 ≤ a.data.length)
    (program : a.account.program = e.runtime.clearing) (disc : a.data.take 8 = encode 8 tag.toNat)
    (wrong : byte a 8 ≠ 7) : Govern.record p pid n tag code s = .err code s := by
  have marker : requireNonDup p Err.invalidAccountData s = .ok () s :=
    (requireNonDup_ok_iff ..).mpr ⟨im.info.marker,rfl⟩
  have owner : requireKeyEq (AccountView.ownerPtr p) pid Err.invalidAccountData s = .ok () s :=
    (requireKeyEq_ok_iff ..).mpr
      ⟨(AccountImage.keyEq im.info.program.bytes.data id.bytes.data).mpr program,rfl⟩
  have header := (AccountImage.tagEq im.bytes (by omega) tag).mpr disc
  have b : s.readU8 (AccountView.dataPtr p+8) = byte a 8 := AccountImage.asByte im.bytes 8 room
  simp only [Govern.record,Bind.bind,SolanaM.bind,marker,owner,AccountView.dataLen,loadU64,
    rawLoadU64,OwnerAdmission.readLength im.info n size,Owner.check,SolanaM.require,beq_self_eq_true,
    ite_true,SolanaM.pure,UInt64.add_zero,header,loadU8,rawLoadU8,b,beq_eq_false_iff_ne.mpr wrong,
    Bool.false_eq_true,ite_false]
  rfl

end Program.GovernInput
