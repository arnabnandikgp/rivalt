import PackedGrant
import LaneEndFind

namespace Program.PackedFind
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedPlan (result)
open AccountView (keyPtr dataPtr)
open GovernInput (Frame keyAfter below)
open OwnerScratch (keepInput Below writeWord pair writePair)
open GovernCheck (Spec)
open AccountImage (asByte keyEq)
variable {s t u : SvmState} {z p pid : Ptr} {a b : Row} {k : Key} {r buf : Ptr} {page : Raw}

def args (s : SvmState) (p : Ptr) :=
  let b := s.stackSp-120
  let t := {s with stackSp := b}
  let t := (t.writeU64 (b+64) 0x765f73726564726f).writeU8 (b+72) 49
  let t := pair t b 0 (b+64) 9
  let t := pair t b 16 (p+10) 32
  let t := pair t b 32 (p+42) 32
  pair t b 48 (p+106) 1

def search (s : SvmState) (p pid : Ptr) :=
  let b := s.stackSp-120
  tryFindProgramAddress b 4 pid (b+80) (b+112) (args s p)

def result (s : SvmState) (p pid : Ptr) : Option (Key × UInt8) :=
  let b := s.stackSp-120
  match search s p pid with
  | .ok rc t => if rc = 0 then
      some (BankWire.identity (readPubkey t (b+80)),t.readU8 (b+112))
    else none
  | _ => none

def lookup (r pid : Ptr) : SolanaM Unit := do
  let a := dataPtr r
  let buf ← stackAlloc 120
  storeU64 buf 64 0x765f73726564726f
  storeU8 buf 72 49
  Owner.seed buf 0 (buf+64) 9
  Owner.seed buf 16 (a+10) 32
  Owner.seed buf 32 (a+42) 32
  Owner.seed buf 48 (a+106) 1
  SolanaM.require ((← tryFindProgramAddress buf 4 pid (buf+80) (buf+112)) == 0) 6025
  requireKeyEq (buf+80) (keyPtr r) 6025
  SolanaM.require ((← loadU8 buf 112) == (← loadU8 a 9)) 6025

theorem prep (room : 120 ≤ s.stackSp.toNat) (p : Ptr) : Frame s (args s p) 120 := by
  let b := s.stackSp-120
  have space : b.toNat+120 = s.stackSp.toNat := by
    unfold b
    rw [u64_sub_toNat_noWrap (by exact room),show (120:Ptr).toNat = 120 by rfl]
    omega
  have first : Below s {s with stackSp := b} b := ⟨rfl,fun _ _ => rfl⟩
  have lo := writeWord first 64 0x765f73726564726f (by change b.toNat+64+8 ≤ _;omega)
  have hi := PackedSeeds.digit (off := 72) lo (by change b.toNat+72+1 ≤ _;omega)
  have f := writePair hi 0 (b+64) 9 (by change b.toNat+0+16 ≤ _;omega)
  have g := writePair f 16 (p+10) 32 (by change b.toNat+16+16 ≤ _;omega)
  have h := writePair g 32 (p+42) 32 (by change b.toNat+32+16 ≤ _;omega)
  have k := writePair h 48 (p+106) 1 (by change b.toNat+48+16 ≤ _;omega)
  exact ⟨space,k.keep,rfl⟩

theorem response (room : 120 ≤ s.stackSp.toNat) (op : search s p pid = .ok 0 t) :
    Frame s t 120 ∧ AccountImage.KeyAt t (s.stackSp-120+80)
      (BankWire.identity (readPubkey t (s.stackSp-120+80))) := by
  let b := s.stackSp-120
  have level : b.toNat+120 = s.stackSp.toNat := (prep room p).level
  have top := s.stackSp.toNat_lt
  have dest : (b+80).toNat = b.toNat+80 := u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  have digit : (b+112).toNat = b.toNat+112 := u64_add_ofNat_toNat_noWrap (k := 112) (by omega)
  have fit : (b+80).toNat+32 ≤ s.stackSp.toNat := by omega
  exact ⟨LaneEndFind.returned (prep room p) fit (by change (b+112).toNat < _;omega) op,
    LaneEndFind.keyAt (Nat.le_trans fit (Nat.le_of_lt top)) rfl⟩

theorem answer (room : 120 ≤ s.stackSp.toNat)
    (addr : Address.Stored s (keyPtr r) page.account.key)
    (data : BytesAt s (dataPtr r) page.data)
    (high : s.stackSp.toNat ≤ (dataPtr r).toNat)
    (size : page.data.length = 6349) :
    lookup r pid s = .ok () t ↔
      result s (dataPtr r) pid = some (page.account.key,byte page 9) ∧
      search s (dataPtr r) pid = .ok 0 t := by
  let b := s.stackSp - 120
  have eq : lookup r pid s = (do
      let rc ← tryFindProgramAddress b 4 pid (b+80) (b+112)
      SolanaM.require (rc == 0) 6025
      requireKeyEq (b+80) (keyPtr r) 6025
      SolanaM.require ((← loadU8 b 112) == (← loadU8 (dataPtr r) 9)) 6025
      : SolanaM Unit) (args s (dataPtr r)) := rfl
  rw [eq,bind_ok_iff]
  change (∃ code u, search s (dataPtr r) pid = .ok code u ∧ _) ↔ _
  cases op : search s (dataPtr r) pid with
  | err => simp
  | ok rc u =>
    by_cases z : rc = 0
    · subst rc
      obtain ⟨fr,image⟩ := response room op
      have k := keyEq image (keyAfter addr fr).bytes.data
      have nonce : u.mem (dataPtr r+9) = byte page 9 :=
        asByte (keepInput data high (below fr)) 9 (by omega)
      simp [bind_ok_iff,OwnerContext.one,require_ok_iff,requireKeyEq_ok_iff,loadU8_ok_iff,
        result,op,k,b,and_assoc]
      intro _
      constructor
      · rintro ⟨rfl,hit⟩;exact ⟨hit.trans nonce,rfl⟩
      · rintro ⟨hit,rfl⟩;exact ⟨rfl,hit.trans nonce.symm⟩
    · simp [bind_ok_iff,OwnerContext.one,require_ok_iff,z]

theorem checked (room : 120 ≤ s.stackSp.toNat)
    (addr : Address.Stored s (keyPtr r) page.account.key)
    (data : BytesAt s (dataPtr r) page.data) (high : s.stackSp.toNat ≤ (dataPtr r).toNat)
    (size : page.data.length = 6349) :
    Spec s (lookup r pid s) 120
      (result s (dataPtr r) pid = some (page.account.key,byte page 9)) := by
  constructor
  · constructor
    · rintro ⟨u,ok⟩;exact ((answer room addr data high size).mp ok).1
    · intro yes
      have step := yes
      unfold result at step
      cases op : search s (dataPtr r) pid with
      | err => simp [op] at step
      | ok rc t =>
        by_cases z : rc = 0
        · subst rc
          exact ⟨t,(answer room addr data high size).mpr ⟨yes,op⟩⟩
        · simp [op,z] at step
  · intro t ok
    exact (response room ((answer room addr data high size).mp ok).2).1

end Program.PackedFind
