import FundSnapshot

namespace Program.FundLookup
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck

/-! The two calls share an 88-byte buffer. For the second call only the
name length and the bump pointer are replaced. Use the intermediate state
returned by the first call when interpreting the second address response. -/
def fundArgs (s : SvmState) (m p : Ptr) : SvmState :=
  let buf := s.stackSp-88
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+48) 0x6363615f646e7566
  let t := pair t buf 0 (buf+48) 4
  let t := pair t buf 16 (AccountView.dataPtr m+42) 4
  pair t buf 32 (AccountView.dataPtr p+9) 1

def fundKey (m p pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU64 buf 48 0x6363615f646e7566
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
  have name := writeWord start 48 0x6363615f646e7566 (by change buf.toNat+48+8 ≤ _;omega)
  have f0 := writePair name 0 (buf+48) 4 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.dataPtr m+42) 4 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (AccountView.dataPtr p+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (fundArgs s m p) = traceOf s := by
    simp only [fundArgs,pairTrace,wordTrace]
    rfl
  exact address (count := 3) (pid := pid) (off := 56) im f2
    (by change buf.toNat+56+32 ≤ _;omega) top quiet bind



def accArgs (t : SvmState) (buf x : Ptr) :=
  let u := pair t buf 0 (buf+48) 8
  pair u buf 32 (AccountView.dataPtr x+9) 1

def accKey (buf x pid : Ptr) : SolanaM Unit := do
  Owner.seed buf 0 (buf+48) 8
  Owner.seed buf 32 (AccountView.dataPtr x+9) 1
  Govern.checkAddress x pid buf 3 (buf+56)

def accResult (t : SvmState) (buf x pid : Ptr) :=
  target (accArgs t buf x) buf 3 pid 56

def keys (m f x pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU64 buf 48 0x6363615f646e7566
  Owner.seed buf 0 (buf+48) 4
  Owner.seed buf 16 (AccountView.dataPtr m+42) 4
  Owner.seed buf 32 (AccountView.dataPtr f+9) 1
  Govern.checkAddress f pid buf 3 (buf+56)
  accKey buf x pid

structure Responses (s : SvmState) (m f x pid : Ptr) (e : Env) (terms cfg prev : Raw) : Prop where
  first : Derives e cfg [Creation.seed "fund",field terms 42 4] (fundResult s m f pid)
  second : ∀ t, fundKey m f pid s = .ok () t →
    Derives e prev [Creation.seed "fund_acc",field terms 42 4] (accResult t (s.stackSp-88) x pid)

theorem splitKeys (s : SvmState) (m f x pid : Ptr) :
    keys m f x pid s = (fundKey m f pid >>= fun _ => accKey (s.stackSp-88) x pid) s := by
  have start (k : Ptr → SolanaM Unit) :
      (stackAlloc 88 >>= k) s = k (s.stackSp-88) {s with stackSp := s.stackSp-88} := rfl
  simp only [fundKey,keys,GovernRole.assoc,start]

theorem checked {s : SvmState} {m f x pid : Ptr} {e : Env} {terms cfg prev : Raw}
    (fi : Image s f cfg) (xi : Image s x prev) (space : 88 ≤ s.stackSp.toNat)
    (h : Responses s m f x pid e terms cfg prev) :
    Spec s (keys m f x pid s) 88
      (e.derive [Creation.seed "fund",field terms 42 4] = some (cfg.account.key,byte cfg 9) ∧
       e.derive [Creation.seed "fund_acc",field terms 42 4] = some (prev.account.key,byte prev 9)) := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl]
    omega
  have first := fund m terms fi space h.first
  have next (t : SvmState) (ok : fundKey m f pid s = .ok () t) :
      Spec s (accKey buf x pid t) 88
        (e.derive [Creation.seed "fund_acc",field terms 42 4] = some (prev.account.key,byte prev 9)) := by
    have frame := first.frame t ok
    have init : Below s t buf := by
      have level := frame.level
      exact ⟨UInt64.toNat_inj.mp (by omega),frame.keep⟩
    have name := writePair init 0 (buf+48) 8 (by change buf.toNat+0+16 ≤ _;omega)
    have last := writePair name 32 (AccountView.dataPtr x+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
    have quiet : traceOf (accArgs t buf x) = traceOf s := by
      simp only [accArgs,pairTrace,frame.trace]
    exact address (count := 3) (pid := pid) (off := 56) xi last
      (by change buf.toNat+56+32 ≤ _;omega) top quiet (h.second t ok)
  rw [splitKeys]
  constructor
  · constructor
    · rintro ⟨u,ok⟩
      obtain ⟨⟨⟩,t,one,two⟩ := (bind_ok_iff ..).mp ok
      exact ⟨first.iff.mp ⟨_,one⟩,(next t one).iff.mp ⟨_,two⟩⟩
    · rintro ⟨a,b⟩
      obtain ⟨t,one⟩ := first.iff.mpr a
      obtain ⟨u,two⟩ := (next t one).iff.mpr b
      exact ⟨u,(bind_ok_iff ..).mpr ⟨(),t,one,two⟩⟩
  · intro u ok
    obtain ⟨⟨⟩,t,one,two⟩ := (bind_ok_iff ..).mp ok
    exact (next t one).frame u two

end Program.FundLookup
