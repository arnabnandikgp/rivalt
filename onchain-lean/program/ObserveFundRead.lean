import ObserveMarkEntry
import RegisterLookup

namespace Program.ObserveFundRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck

def fundArgs (s : SvmState) (m p : Ptr) : SvmState :=
  let buf := s.stackSp-88
  let t := {s with stackSp := buf}
  let t := t.writeU32 (buf+48) 0x646e7566
  let t := pair t buf 0 (buf+48) 4
  let t := pair t buf 16 (AccountView.dataPtr m+42) 4
  pair t buf 32 (AccountView.dataPtr p+9) 1

def fundKey (m p pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU32 buf 48 0x646e7566
  Owner.seed buf 0 (buf+48) 4
  Owner.seed buf 16 (AccountView.dataPtr m+42) 4
  Owner.seed buf 32 (AccountView.dataPtr p+9) 1
  Govern.checkAddress p pid buf 3 (buf+56)

def fundResult (s : SvmState) (m p pid : Ptr) :=
  target (fundArgs s m p) (s.stackSp-88) 3 pid 56

theorem fund {s : SvmState} {p pid : Ptr} {a : Raw} (m : Ptr) (terms : Raw) {e : Env}
    (im : Image s p a) (space : 88 ≤ s.stackSp.toNat)
    (bind : Derives e a [Creation.seed "fund",field terms 42 4]
      (fundResult s m p pid)) :
    Spec s (fundKey m p pid s) 88
      (e.derive [Creation.seed "fund",field terms 42 4] =
        some (a.account.key,byte a 9)) := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := RegisterLookup.writeFour start 48 0x646e7566 (by change buf.toNat+48+4 ≤ _;omega)
  have f0 := writePair name 0 (buf+48) 4 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.dataPtr m+42) 4 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (AccountView.dataPtr p+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (fundArgs s m p) = traceOf s := by
    simp only [fundArgs,pairTrace,RegisterLookup.fourTrace]
    rfl
  exact address (count := 3) (pid := pid) (off := 56) im f2
    (by change buf.toNat+56+32 ≤ _;omega) top quiet bind


structure View (s : SvmState) (m p pid : Ptr) (e : Env) (terms a : Raw) : Prop where
  info : Image s p a
  id : Address.Stored s pid e.runtime.clearing
  market : Address.Stored s (AccountView.keyPtr m) terms.account.key
  size : a.data.length = 283
  room : 88 ≤ s.stackSp.toNat
  address : Derives e a [Creation.seed "fund",field terms 42 4] (fundResult s m p pid)

def check (m p pid : Ptr) : SolanaM Unit := do
  Govern.record p pid 283 0x70b07353a75d9d9c
  requireWritable p
  requireKeyEq (AccountView.dataPtr p+10) (AccountView.keyPtr m)

def limits (fp : Ptr) : SolanaM Unit := do
  Owner.check ((← loadU8 fp 42) <= 1 && (← loadU32 fp 63) <= 32)

theorem checked {s : SvmState} {m p pid : Ptr} {e : Env} {terms a : Raw}
    (h : View s m p pid e terms a) :
    Spec s (Observe.funding m p pid s) 88 (Observation.funding e terms a ∧ a.account.writable = true) := by
  have header (t : SvmState) := GovernInput.record (e := e) (t := t) h.info h.id 283
    0x70b07353a75d9d9c h.size (by rw [h.size];decide)
  have front (t : SvmState) : check m p pid s = .ok () t ↔
      (Header e a 283 0x70b07353a75d9d9c ∧ a.account.writable = true ∧
       key a 10 = terms.account.key) ∧ t = s := by
    have w : (¬s.mem (p+ABI.accIsWritableOffset) = 0) ↔ a.account.writable = true := h.info.writable
    have x : readPubkey s (AccountView.dataPtr p+10) = readPubkey s (AccountView.keyPtr m) ↔
        key a 10 = terms.account.key := GovernInput.linked h.info h.market 10 (by rw [h.size];decide)
    simp [check,bind_ok_iff,OwnerContext.one,header,requireWritable_ok_iff,requireKeyEq_ok_iff,w,and_assoc]
    grind
  have last (t : SvmState) (_ : fundKey m p pid s = .ok () t) (frame : Frame s t 88) :
      Spec t (limits (AccountView.dataPtr p) t) 0 (byte a 42 ≤ 1 ∧ Wire.read a.data 63 4 ≤ 32) := by
    have b := (after h.info frame).bytes
    have flag : t.mem (AccountView.dataPtr p+42) = byte a 42 :=
      AccountImage.asByte b 42 (by rw [h.size];decide)
    have n : (t.readU32 (AccountView.dataPtr p+63)).toNat = Wire.read a.data 63 4 :=
      read32 b 63 (by rw [h.size];decide)
    have cap : t.readU32 (AccountView.dataPtr p+63) ≤ 32 ↔ Wire.read a.data 63 4 ≤ 32 := by
      rw [UInt32.le_iff_toNat_le,n];rfl
    apply asSpec
    intro u
    simp [limits,Owner.check,bind_ok_iff,require_ok_iff,cap,flag,and_assoc]
  have parts : Observe.funding m p pid =
      (check m p pid >>= fun _ => fundKey m p pid >>= fun _ => limits (AccountView.dataPtr p)) := by
    simp only [check,fundKey,GovernRole.assoc]
    rfl
  rw [parts]
  apply GovernCheck.change (before front (combine (fund m terms h.info h.room h.address) last))
  simp only [Header,Observation.funding,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,
    GovernContract.record_iff,GovernContract.Record,and_assoc]
  constructor
  · rintro ⟨pr,ex,sz,tag,ver,w,key,addr,flag,n⟩
    exact ⟨pr,ex,sz,tag,ver,addr,key,flag,n,w⟩
  · rintro ⟨pr,ex,sz,tag,ver,addr,key,flag,n,w⟩
    exact ⟨pr,ex,sz,tag,ver,w,key,addr,flag,n⟩

end Program.ObserveFundRead
