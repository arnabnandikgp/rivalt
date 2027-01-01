import CohortCloseCreateSeeds

namespace Program.CohortCloseCreateFind
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OwnerScratch (pair)
open AccountView (keyPtr)
open CohortCloseCreate (derive)
variable {s t u v : SvmState} {d pid buf : Ptr}
variable {b k : UInt8} {a : OrderRule.Row}

open AccountImage (KeyAt keyEq)
open CreateFind (result lookup)

/-- The output address can be overwritten after it has been checked.
The additional signer descriptor must leave the bump intact. -/
def finish (s : SvmState) (buf : Ptr) :=
  pair (pair s buf 96 (buf+144) 1) buf 112 buf 7

theorem keep (s : SvmState) (buf : Ptr) (room : buf.toNat + 160 ≤ 2^64) :
    (finish s buf).readU8 (buf+144) = s.readU8 (buf+144) := by
  have b : (buf+144).toNat = buf.toNat+144 := u64_add_ofNat_toNat_noWrap (k:=144) (by omega)
  have a : (buf+112).toNat = buf.toNat+112 := u64_add_ofNat_toNat_noWrap (k:=112) (by omega)
  have c : (buf+(112+8)).toNat = buf.toNat+120 := u64_add_ofNat_toNat_noWrap (k:=120) (by omega)
  rw [finish,← CreateFind.keep s buf 96 (buf+144) 1 room (by decide)]
  generalize pair s buf 96 (buf+144) 1 = t
  unfold pair SvmState.readU8
  rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),
    MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]

theorem returned {key : Key} (room : buf.toNat+160 ≤ 2^64)
    (image : ∀ u, lookup s buf 6 pid = .ok 0 u → KeyAt u (AccountView.keyPtr d) key)
    (b : UInt8) (post : SvmState) :
    CohortCloseCreate.derive d pid buf s = .ok b post ↔
      result buf (lookup s buf 6 pid) = some (key,b) ∧
      ∃ u, lookup s buf 6 pid = .ok 0 u ∧ post = finish u buf := by
  have step : CohortCloseCreate.derive d pid buf s =
      match lookup s buf 6 pid with
      | .err code t => .err code t
      | .ok rc u => (do
        Owner.check (rc == 0)
        requireKeyEq (buf+112) (AccountView.keyPtr d) Err.invalidSeeds
        Owner.seed buf 96 (buf+144) 1
        Owner.seed buf 112 buf 7
        loadU8 buf 144 : SolanaM UInt8) u := by
    simp only [CohortCloseCreate.derive,Bind.bind,SolanaM.bind,lookup]
    cases tryFindProgramAddress buf 6 pid (buf+112) (buf+144) s <;> rfl
  rw [step]
  cases call : lookup s buf 6 pid with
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
      have same := keep u buf room
      unfold finish SvmState.readU8 at same
      unfold finish
      rw [same]
      exact and_congr eq_comm Iff.rfl
    · simp [bind_ok_iff,Owner.check,require_ok_iff,result,zero]

end Program.CohortCloseCreateFind
