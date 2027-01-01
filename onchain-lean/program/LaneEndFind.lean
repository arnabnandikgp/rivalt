import LaneEndWitnessHeader
import CashVaultBuffer

namespace Program.LaneEndFind
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts GovernInput OwnerScratch
open AccountView (dataPtr keyPtr)
variable {m p b r n q pid bump dest : Ptr} {bytes : Nat} {id : Key}

def answer (dest : Ptr) : SvmStep Ptr → Option Key
  | .ok rc post => if rc == 0 then some (BankWire.identity (readPubkey post dest)) else none
  | .err _ _ => none

theorem named {step : SvmStep Ptr} (ok : answer dest step = some id) :
    ∃ u, step = .ok 0 u ∧ BankWire.identity (readPubkey u dest) = id := by
  cases step with
  | err c post => contradiction
  | ok rc post =>
    by_cases z : rc = 0
    · subst rc
      exact ⟨post,rfl,Option.some.inj ok⟩
    · simp [answer,z] at ok

theorem returned (fr : Frame s t bytes) (fit : dest.toNat+32 ≤ s.stackSp.toNat)
    (inside : bump.toNat < s.stackSp.toNat)
    (ok : tryFindProgramAddress b n pid dest bump t = .ok 0 u) :
    Frame s u bytes := by
  have hi := s.stackSp.toNat_lt
  refine ⟨?_,?_,(CollectCall.quiet ok).trans fr.trace⟩
  · rw [tryFindProgramAddress_preservesStackSp _ _ _ _ _ _ _ _ ok]
    exact fr.level
  · intro j high
    exact (CollectCall.preserved ok (by omega) j (by omega) (by omega)).trans (fr.keep j high)

theorem keyAt (fit : dest.toNat+32 ≤ 2^64)
    (same : BankWire.identity (readPubkey u dest) = id) :
    AccountImage.KeyAt u dest id := by
  rw [← same]
  have h := BankWire.stored (s:={u with stackSp := 0}) (p:=dest) (Nat.zero_le _) fit
  exact h.bytes.data

def args (s : SvmState) (m : Ptr) :=
  let b := s.stackSp-128
  let t := {s with stackSp := b}
  let t := (t.writeU64 (b+64) 0x725f726564617274).writeU64 (b+72) 0x6c617564697365
  let t := t.writeU16 (b+80) 0
  let t := pair t b 0 (b+64) 15
  let t := pair t b 16 (m+10) 32
  let t := pair t b 32 (m+42) 32
  pair t b 48 (b+80) 2

def search (s : SvmState) (m pid : Ptr) :=
  let b := s.stackSp-128
  tryFindProgramAddress b 4 pid (b+88) (b+120) (args s m)

theorem stores (room : 128 ≤ s.stackSp.toNat) (m : Ptr) :
    Frame s (args s m) 128 := by
  let b := s.stackSp-128
  have space : b.toNat+128 = s.stackSp.toNat := by
    unfold b
    rw [u64_sub_toNat_noWrap (by exact room),show (128:Ptr).toNat = 128 by rfl]
    omega
  have first : Below s {s with stackSp := b} b := ⟨rfl,fun _ _ => rfl⟩
  have lo := writeWord first 64 0x725f726564617274 (by change b.toNat+64+8 ≤ _;omega)
  have hi := writeWord lo 72 0x6c617564697365 (by change b.toNat+72+8 ≤ _;omega)
  have home := CashVaultBuffer.writeHalf hi 80 0 (by change b.toNat+80+2 ≤ _;omega)
  have a := writePair home 0 (b+64) 15 (by change b.toNat+0+16 ≤ _;omega)
  have c := writePair a 16 (m+10) 32 (by change b.toNat+16+16 ≤ _;omega)
  have d := writePair c 32 (m+42) 32 (by change b.toNat+32+16 ≤ _;omega)
  have endAt := writePair d 48 (b+80) 2 (by change b.toNat+48+16 ≤ _;omega)
  exact ⟨space,endAt.keep,rfl⟩

theorem found (room : 128 ≤ s.stackSp.toNat)
    (yes : answer (s.stackSp-128+88) (search s m pid) = some id) :
    ∃ t, search s m pid = .ok 0 t ∧ Frame s t 128 ∧
      AccountImage.KeyAt t (s.stackSp-128+88) id := by
  obtain ⟨t,step,key⟩ := named yes
  have fr := stores room m
  let b := s.stackSp-128
  have lev : b.toNat+128 = s.stackSp.toNat := fr.level
  have hi := s.stackSp.toNat_lt
  have addr : (b+88).toNat = b.toNat+88 := u64_add_ofNat_toNat_noWrap (k:=88) (by omega)
  have bump : (b+120).toNat = b.toNat+120 := u64_add_ofNat_toNat_noWrap (k:=120) (by omega)
  have fit : (b+88).toNat+32 ≤ s.stackSp.toNat := by omega
  exact ⟨t,step,returned fr fit (by change (b+120).toNat < _;omega) step,
    keyAt (Nat.le_trans fit (Nat.le_of_lt hi)) key⟩

def find (m pid : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 128
  storeU64 buf 64 0x725f726564617274
  storeU64 buf 72 0x6c617564697365
  storeU16 buf 80 0
  Owner.seed buf 0 (buf+64) 15
  Owner.seed buf 16 (m+10) 32
  Owner.seed buf 32 (m+42) 32
  Owner.seed buf 48 (buf+80) 2
  Owner.check ((← tryFindProgramAddress buf 4 pid (buf+88) (buf+120)) == 0)
  return buf+88

theorem call (s : SvmState) (m pid : Ptr) :
    find m pid s = match search s m pid with
    | .ok rc t => (do
        Owner.check (rc == 0)
        pure (s.stackSp-128+88)) t
    | .err c t => .err c t := by
  change ((fun _ => search s m pid) >>= fun rc => do
    Owner.check (rc == 0)
    pure (s.stackSp-128+88) : SolanaM Ptr) s = _
  simp only [Bind.bind,SolanaM.bind]
  cases search s m pid <;> rfl

theorem accepted (room : 128 ≤ s.stackSp.toNat)
    (yes : answer (s.stackSp-128+88) (search s m pid) = some id) :
    ∃ t, find m pid s = .ok (s.stackSp-128+88) t ∧ Frame s t 128 ∧
      AccountImage.KeyAt t (s.stackSp-128+88) id := by
  obtain ⟨t,step,fr,key⟩ := found room yes
  exact ⟨t,by rw [call,step];rfl,fr,key⟩

theorem denied (no : answer (s.stackSp-128+88) (search s m pid) = none) :
    ∃ c t, find m pid s = .err c t ∧ traceOf t = traceOf s := by
  have quiet : observed (search s m pid) = traceOf s :=
    BankActiveQuiet.search _ _ _ _ _ _
  rw [call]
  cases step : search s m pid with
  | err c t =>
    rw [step] at quiet
    exact ⟨c,t,rfl,quiet⟩
  | ok rc t =>
    rw [step] at quiet no
    have nz : (rc == 0) = false := by
      cases z : rc == 0 <;> simp [answer,z] at no ⊢
    refine ⟨Err.invalidAccountData,t,?_,quiet⟩
    simp only [nz]
    rfl

end Program.LaneEndFind
