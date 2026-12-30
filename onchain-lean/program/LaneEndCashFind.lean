import LaneEndLookup

namespace Program.LaneEndCashFind
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts GovernInput OwnerScratch
open AccountView (dataPtr keyPtr)
variable {m p b r n q pid bump dest : Ptr} {bytes : Nat} {id : Key}
open LaneEndFind (answer returned)
variable {d : Ptr} {domain : Raw}

abbrev buf (s : SvmState) := s.stackSp-96

def args (s : SvmState) (d : Ptr) :=
  let b := buf s
  let t := {s with stackSp := b}
  let t := t.writeU64 (b+48) 0x6e69616d6f64
  let t := pair t b 0 (b+48) 6
  pair t b 16 (d+10) 2

def revised (u : SvmState) (b : Ptr) :=
  let v := u.writeU64 (b+48) 0x68736163
  let v := pair v b 0 (b+48) 4
  pair v b 32 (b+52) 2

def search (t : SvmState) (b n pid : Ptr) :=
  tryFindProgramAddress b n pid (b+56) (b+88) t

def domainKey (d pid : Ptr) : SolanaM Ptr := do
  let b ← stackAlloc 96
  storeU64 b 48 0x6e69616d6f64
  Owner.seed b 0 (b+48) 6
  Owner.seed b 16 (d+10) 2
  Owner.check ((← tryFindProgramAddress b 2 pid (b+56) (b+88)) == 0)
  return b

def cashKey (b pid : Ptr) : SolanaM Ptr := do
  storeU64 b 48 0x68736163
  Owner.seed b 0 (b+48) 4
  Owner.seed b 32 (b+52) 2
  Owner.check ((← tryFindProgramAddress b 3 pid (b+56) (b+88)) == 0)
  return b+56

theorem stored (room : 96 ≤ s.stackSp.toNat) (d : Ptr) :
    Frame s (args s d) 96 := by
  let b := buf s
  have top : b.toNat+96 = s.stackSp.toNat := by
    unfold b buf
    rw [u64_sub_toNat_noWrap (by exact room),show (96:Ptr).toNat = 96 by rfl]
    omega
  have first : Below s {s with stackSp := b} b := ⟨rfl,fun _ _ => rfl⟩
  have name := writeWord first 48 0x6e69616d6f64 (by change b.toNat+48+8 ≤ _;omega)
  have a := writePair name 0 (b+48) 6 (by change b.toNat+0+16 ≤ _;omega)
  have z := writePair a 16 (d+10) 2 (by change b.toNat+16+16 ≤ _;omega)
  exact ⟨top,z.keep,rfl⟩

theorem saved (fr : Frame s t 96) (sp : t.stackSp = buf s) :
    Frame s (revised t (buf s)) 96 := by
  let b := buf s
  have top : b.toNat+96 = s.stackSp.toNat := by rw [← fr.level,sp]
  have first : Below s t b := ⟨sp,fr.keep⟩
  have name := writeWord first 48 0x68736163 (by change b.toNat+48+8 ≤ _;omega)
  have a := writePair name 0 (b+48) 4 (by change b.toNat+0+16 ≤ _;omega)
  have z := writePair a 32 (b+52) 2 (by change b.toNat+32+16 ≤ _;omega)
  exact ⟨fr.level,z.keep,fr.trace⟩

theorem found (fr : Frame s t 96) (sp : t.stackSp = buf s)
    (yes : answer (buf s+56) (search t (buf s) n pid) = some id) :
    ∃ u, search t (buf s) n pid = .ok 0 u ∧ Frame s u 96 ∧ u.stackSp = buf s ∧
      AccountImage.KeyAt u (buf s+56) id := by
  obtain ⟨u,op,key⟩ := LaneEndFind.named yes
  have top := fr.level
  rw [sp] at top
  have hi := s.stackSp.toNat_lt
  have addr : (buf s+56).toNat = (buf s).toNat+56 :=
    u64_add_ofNat_toNat_noWrap (k:=56) (by omega)
  have offset : (buf s+88).toNat = (buf s).toNat+88 :=
    u64_add_ofNat_toNat_noWrap (k:=88) (by omega)
  unfold search at op
  exact ⟨u,op,returned fr (by omega) (by omega) op,
    (tryFindProgramAddress_preservesStackSp _ _ _ _ _ _ _ _ op).trans sp,
    LaneEndFind.keyAt (by omega) key⟩

def checked (out : Ptr) : SvmStep Ptr → SvmStep Ptr
  | .ok rc t => if rc = 0 then .ok out t else .err Err.invalidAccountData t
  | .err c t => .err c t

theorem domainCall (s : SvmState) (d pid : Ptr) :
    domainKey d pid s = checked (buf s) (search (args s d) (buf s) 2 pid) := by
  change ((fun _ => search (args s d) (buf s) 2 pid) >>= fun rc => do
    Owner.check (rc == 0)
    pure (buf s) : SolanaM Ptr) s = _
  simp only [Bind.bind,SolanaM.bind]
  cases search (args s d) (buf s) 2 pid with
  | err => rfl
  | ok rc t =>
    by_cases z : rc = 0
    · subst rc;rfl
    · simp only [checked,ite_eq_right z,Bool.eq_false_iff.mpr (mt beq_iff_eq.mp z)]
      rfl

theorem cashCall (t : SvmState) (b pid : Ptr) :
    cashKey b pid t = checked (b+56) (search (revised t b) b 3 pid) := by
  change ((fun _ => search (revised t b) b 3 pid) >>= fun rc => do
    Owner.check (rc == 0)
    pure (b+56) : SolanaM Ptr) t = _
  simp only [Bind.bind,SolanaM.bind]
  cases search (revised t b) b 3 pid with
  | err => rfl
  | ok rc u =>
    by_cases z : rc = 0
    · subst rc;rfl
    · simp only [checked,ite_eq_right z,Bool.eq_false_iff.mpr (mt beq_iff_eq.mp z)]
      rfl

theorem missing (fr : Frame s t 96) (no : answer (b+56) (search t b n pid) = none) (out : Ptr) :
    ∃ code u, checked out (search t b n pid) = .err code u ∧ traceOf u = traceOf s := by
  have quiet : observed (search t b n pid) = traceOf s :=
    (BankActiveQuiet.search _ _ _ _ _ _).trans fr.trace
  cases ret : search t b n pid with
  | err c u => rw [ret] at quiet;exact ⟨c,u,rfl,quiet⟩
  | ok rc u =>
    rw [ret] at quiet no
    have nz : rc ≠ 0 := by intro z;subst rc;contradiction
    exact ⟨Err.invalidAccountData,u,by rw [checked,ite_eq_right nz],quiet⟩

end Program.LaneEndCashFind
