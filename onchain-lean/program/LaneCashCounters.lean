import LaneCashPosting

namespace Program.LaneCashCounters
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideMemory (value Fits Apart Stored)
open LaneCashBacking (Allocation space)
open LaneCashDebt (charge dust)
open LaneEndCredit (limit total)
variable {s t u v z : SvmState} {ctx ip l pool seq : Ptr}
    {a : Allocation} {d f : Nat}
open LaneCashJournal (Layout Reads book finish locate)

open LaneCashShift (Ready)
open LaneCashPosting (stable)

def next (u : SvmState) (l : Ptr) (a : Allocation) :=
  u.writeU64 (l+68) (UInt64.ofNat (a.ledger.sequence+1))

theorem counter (layout : Layout ctx l pool) (h : Ready t ctx l pool a d f)
    (posted : CollectPost.Posted t u pool (ctx+160) seq) :
    (u.readU64 (l+68)).toNat = a.ledger.sequence := by
  exact (congrArg UInt64.toNat (stable layout posted 68 (by decide))).trans h.counter

theorem keep (layout : Layout ctx l pool) (a : Allocation) (u : SvmState) :
    (∀ j : Ptr, j.toNat < l.toNat+68 ∨ l.toNat+76 ≤ j.toNat → (next u l a).mem j = u.mem j) ∧
    value (next u l a) (pool+48) = value u (pool+48) ∧
    value (next u l a) (pool+64) = value u (pool+64) ∧
    (next u l a).readU64 (pool+80) = u.readU64 (pool+80) := by
  obtain ⟨_,_,_,_,_⟩ := layout
  have b : (pool+48).toNat = pool.toNat+48 := u64_add_ofNat_toNat_noWrap (k:=48) (by omega)
  have c : (pool+64).toNat = pool.toNat+64 := u64_add_ofNat_toNat_noWrap (k:=64) (by omega)
  have e : (pool+80).toNat = pool.toNat+80 := u64_add_ofNat_toNat_noWrap (k:=80) (by omega)
  have g : (l+68).toNat = l.toNat+68 := u64_add_ofNat_toNat_noWrap (k:=68) (by omega)
  have frame (j : Ptr) (out : j.toNat < l.toNat+68 ∨ l.toNat+76 ≤ j.toNat) :
      (next u l a).mem j = u.mem j :=
    MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  exact ⟨frame,WideMemory.unchanged (by unfold Fits;omega) (fun j _ _ => frame j (by omega)),
    WideMemory.unchanged (by unfold Fits;omega) (fun j _ _ => frame j (by omega)),
    MemBytes.readU64_of_mem_eq (by omega) (fun j _ _ => frame j (by omega))⟩

theorem wrote (layout : Layout ctx l pool) (h : Ready t ctx l pool a d f)
    (posted : CollectPost.Posted t u pool (ctx+160) seq) (ok : a.ledger.sequence+1 < 2^64) :
    finish l pool u = .ok seq (next u l a) := by
  have bump : Owner.bump l 68 u = .ok () (next u l a) := by
    rw [OwnerProof.bumpStep,LaneCashPosting.increment (counter layout h posted) ok];rfl
  have get : loadU64 pool 80 (next u l a) = .ok seq (next u l a) := by
    rw [← posted.revision,← (keep layout a u).2.2.2];rfl
  rw [finish,CollectSequence.bind bump,get]

theorem over (layout : Layout ctx l pool) (h : Ready t ctx l pool a d f)
    (posted : CollectPost.Posted t u pool (ctx+160) seq) (no : ¬ a.ledger.sequence+1 < 2^64) :
    finish l pool u = .err 6010 u := by
  have bump : Owner.bump l 68 u = .err 6010 u := by
    have fail : Transfer.next (u.readU64 (l+68)) = none := by
      rw [BankActivationResult.full,counter layout h posted]
      exact no
    rw [OwnerProof.bumpStep,fail]
  rw [finish,CollectSequence.refused bump]

end Program.LaneCashCounters
