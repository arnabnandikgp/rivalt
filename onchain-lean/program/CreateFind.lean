import CreateStore

namespace Program.CreateFind
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts AccountImage OwnerScratch

/-! Recover the actual address and bump from a successful syscall. The
caller supplies the host derivation table and account layout. The check
against the destination and the final load of the bump are proved here. -/

def lookup (s : SvmState) (buf count pid : Ptr) :=
  tryFindProgramAddress buf count pid (buf+112) (buf+144) s

def result (buf : Ptr) (step : SvmStep UInt64) : Option (Key × UInt8) :=
  match step with
  | .err _ _ => none
  | .ok rc u => if rc = 0 then
      some (BitVec.ofNat 256 (decode (pub (readPubkey u (buf+112)))),u.readU8 (buf+144))
    else none

def finish (u : SvmState) (buf count : Ptr) :=
  pair (pair u buf (count*16) (buf+144) 1) buf 96 buf (count+1)

theorem keep (s : SvmState) (buf off ptr n : Ptr)
    (room : buf.toNat+160 ≤ 2^64) (small : off.toNat ≤ 96) :
    (pair s buf off ptr n).readU8 (buf+144) = s.readU8 (buf+144) := by
  have b : (buf+144).toNat = buf.toNat+144 := u64_add_ofNat_toNat_noWrap (k := 144) (by omega)
  have start : (buf+off).toNat = buf.toNat+off.toNat := u64_add_toNat_noWrap (by omega)
  have j : (off+8).toNat = off.toNat+8 := u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have endPos : (buf+(off+8)).toNat = buf.toNat+(off+8).toNat := u64_add_toNat_noWrap (by omega)
  unfold pair SvmState.readU8
  rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),
    MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]

theorem bump (s : SvmState) (buf count : Ptr)
    (room : buf.toNat+160 ≤ 2^64) (small : count ≤ 5) :
    (finish s buf count).readU8 (buf+144) = s.readU8 (buf+144) := by
  have bound : (count*16).toNat ≤ 96 := by
    rw [UInt64.toNat_mul,show (16:Ptr).toNat = 16 by rfl]
    have le : count.toNat ≤ 5 := small
    rw [Nat.mod_eq_of_lt (by omega)]
    omega
  rw [finish,keep _ _ _ _ _ room (by decide),keep _ _ _ _ _ room bound]

theorem returned {s : SvmState} {d pid buf count : Ptr} {key : Key}
    (room : buf.toNat+160 ≤ 2^64) (small : count ≤ 5)
    (image : ∀ u, lookup s buf count pid = .ok 0 u → KeyAt u (AccountView.keyPtr d) key)
    (b : UInt8) (post : SvmState) :
    Create.find d pid buf count s = .ok b post ↔
      result buf (lookup s buf count pid) = some (key,b) ∧
      ∃ u, lookup s buf count pid = .ok 0 u ∧ post = finish u buf count := by
  have ok : Owner.check (decide (count ≤ 5)) s = .ok () s := by rw [decide_eq_true small];rfl
  have step : Create.find d pid buf count s =
      match lookup s buf count pid with
      | .err code t => .err code t
      | .ok rc u => (do
        Owner.check (rc == 0)
        requireKeyEq (buf+112) (AccountView.keyPtr d)
        Owner.seed buf (count*16) (buf+144) 1
        Owner.seed buf 96 buf (count+1)
        loadU8 buf 144 : SolanaM UInt8) u := by
    simp only [Create.find,Bind.bind,SolanaM.bind,ok,lookup]
    cases tryFindProgramAddress buf count pid (buf+112) (buf+144) s <;> rfl
  rw [step]
  cases call : lookup s buf count pid with
  | err => simp [result]
  | ok rc u =>
    by_cases zero : rc = 0
    · subst rc
      have eq := keyEq (Address.resultKey u (buf+112)) (image _ call)
      have seedEq (p off v n : Ptr) (a : SvmState) :
          Owner.seed p off v n a = .ok () (pair a p off v n) := rfl
      simp [bind_ok_iff,OwnerContext.one,Owner.check,require_ok_iff,requireKeyEq_ok_iff,result,eq,
        seedEq,and_assoc]
      intro _
      have keepBump := bump u buf count room small
      unfold finish SvmState.readU8 at keepBump
      unfold finish
      rw [keepBump]
      exact and_congr eq_comm Iff.rfl
    · simp [bind_ok_iff,Owner.check,require_ok_iff,result,zero]

end Program.CreateFind
