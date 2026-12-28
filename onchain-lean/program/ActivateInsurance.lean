import ActivateCounters

namespace Program.ActivateInsurance
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck

def insArgs (s : SvmState) (m p : Ptr) : SvmState :=
  let buf := s.stackSp-88
  let t := {s with stackSp := buf}
  let t := t.writeU32 (buf+48) 0x736e69
  let t := pair t buf 0 (buf+48) 3
  let t := pair t buf 16 (AccountView.dataPtr m+42) 4
  pair t buf 32 (AccountView.dataPtr p+9) 1

def insKey (m p pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU32 buf 48 0x736e69
  Owner.seed buf 0 (buf+48) 3
  Owner.seed buf 16 (AccountView.dataPtr m+42) 4
  Owner.seed buf 32 (AccountView.dataPtr p+9) 1
  Govern.checkAddress p pid buf 3 (buf+56)

def insResult (s : SvmState) (m p pid : Ptr) :=
  target (insArgs s m p) (s.stackSp-88) 3 pid 56

theorem ins {s : SvmState} {p pid : Ptr} {a : Raw} (m : Ptr) (terms : Raw) {e : Env}
    (im : Image s p a) (space : 88 ≤ s.stackSp.toNat)
    (bind : Derives e a [Creation.seed "ins",field terms 42 4]
      (insResult s m p pid)) :
    Spec s (insKey m p pid s) 88
      (e.derive [Creation.seed "ins",field terms 42 4] =
        some (a.account.key,byte a 9)) := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := RegisterLookup.writeFour start 48 0x736e69 (by change buf.toNat+48+4 ≤ _;omega)
  have f0 := writePair name 0 (buf+48) 3 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.dataPtr m+42) 4 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (AccountView.dataPtr p+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (insArgs s m p) = traceOf s := by
    simp only [insArgs,pairTrace,RegisterLookup.fourTrace]
    rfl
  exact address (count := 3) (pid := pid) (off := 56) im f2
    (by change buf.toNat+56+32 ≤ _;omega) top quiet bind


structure View (s : SvmState) (m p pid : Ptr) (e : Env) (terms a : Raw) : Prop where
  info : Image s p a
  id : Address.Stored s pid e.runtime.clearing
  market : Address.Stored s (AccountView.keyPtr m) terms.account.key
  size : a.data.length = 92
  room : 88 ≤ s.stackSp.toNat
  address : Derives e a [Creation.seed "ins",field terms 42 4] (insResult s m p pid)

def check (m p pid : Ptr) : SolanaM Unit := do
  Govern.record p pid 92 0xe1970b03a7939a88 6013
  requireKeyEq (AccountView.dataPtr p+10) (AccountView.keyPtr m)


def funded (fp : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 fp 76) > 0) 6013

def Ready (e : Env) (terms a : Raw) :=
  Governance.record e a [Creation.seed "ins",field terms 42 4] 92 [136,154,147,167,3,11,151,225] = true ∧
    key a 10 = terms.account.key ∧ 0 < word a 76

theorem checked {s : SvmState} {m p pid : Ptr} {e : Env} {terms a : Raw}
    (h : View s m p pid e terms a) :
    Spec s (Activate.insurance m p pid s) 88 (Ready e terms a) := by
  have header (t : SvmState) := GovernInput.record (e := e) (t := t) h.info h.id 92
    0xe1970b03a7939a88 h.size (by rw [h.size];decide) 6013
  have front (t : SvmState) : check m p pid s = .ok () t ↔
      (Header e a 92 0xe1970b03a7939a88 ∧ key a 10 = terms.account.key) ∧ t = s := by
    have x : readPubkey s (AccountView.dataPtr p+10) = readPubkey s (AccountView.keyPtr m) ↔
        key a 10 = terms.account.key := GovernInput.linked h.info h.market 10 (by rw [h.size];decide)
    simp only [check,bind_ok_iff,OwnerContext.one,header,requireKeyEq_ok_iff]
    grind
  have last (t : SvmState) (_ : insKey m p pid s = .ok () t) (frame : Frame s t 88) :
      Spec t (funded (AccountView.dataPtr p) t) 0 (0 < word a 76) := by
    have cash : t.readU64 (AccountView.dataPtr p+76) = word a 76 :=
      OwnerRead.wordAt (after h.info frame).bytes 76 (by rw [h.size];decide)
    apply asSpec
    intro u
    simp [funded,bind_ok_iff,require_ok_iff,cash]
    grind
  have parts : Activate.insurance m p pid =
      (check m p pid >>= fun _ => insKey m p pid >>= fun _ => funded (AccountView.dataPtr p)) := by
    simp only [check,insKey,GovernRole.assoc]
    rfl
  rw [parts]
  apply GovernCheck.change (before front (combine (ins m terms h.info h.room h.address) last))
  simp only [Header,Ready,GovernContract.record_iff,GovernContract.Record,and_assoc]
  constructor
  · rintro ⟨pr,ex,sz,tag,ver,key,addr,pos⟩
    exact ⟨pr,ex,sz,tag,ver,addr,key,pos⟩
  · rintro ⟨pr,ex,sz,tag,ver,addr,key,pos⟩
    exact ⟨pr,ex,sz,tag,ver,key,addr,pos⟩

end Program.ActivateInsurance
