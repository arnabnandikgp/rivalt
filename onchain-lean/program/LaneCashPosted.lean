import LaneCashCounters

namespace Program.LaneCashPosted
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideMemory (value Fits Apart Stored)
open LaneCashBacking (Allocation space)
open LaneCashDebt (charge dust)
open LaneEndCredit (limit total)
variable {s t u v z : SvmState} {ctx ip l pool seq : Ptr}
    {a : Allocation} {d f : Nat}
open LaneCashJournal (Layout Reads book finish locate)

open LaneCashShift (Ready)
open LaneCashCounters (next)
open LaneCashPosting (stable)

structure Image (t : SvmState) (l pool : Ptr) (a : Allocation) : Prop where
  active : (t.readU64 (l+44)).toNat = a.ledger.active
  fees : (t.readU64 (l+52)).toNat = a.ledger.fees
  allocated : (t.readU64 (l+60)).toNat = a.ledger.settlement
  counter : (t.readU64 (l+68)).toNat = a.ledger.sequence
  principal : value t (pool+48) = a.pool
  extra : value t (pool+64) = a.surplus
  revision : (t.readU64 (pool+80)).toNat = a.sequence

structure Output (s t : SvmState) (l pool : Ptr) (a : Allocation) : Prop where
  fields : Image t l pool a
  keep : ∀ j : Ptr, (j.toNat < l.toNat+44 ∨ l.toNat+52 ≤ j.toNat) →
    (j.toNat < l.toNat+60 ∨ l.toNat+76 ≤ j.toNat) →
    (j.toNat < pool.toNat+48 ∨ pool.toNat+88 ≤ j.toNat) → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

theorem assembled (l pool : Ptr) (a : Allocation) (d k z : Nat) (t : SvmState)
    (active : (t.readU64 (l+44)).toNat = a.ledger.active - k)
    (fees : (t.readU64 (l+52)).toNat = a.ledger.fees)
    (settlement : (t.readU64 (l+60)).toNat = a.ledger.settlement + k)
    (counter : (t.readU64 (l+68)).toNat = a.ledger.sequence+1)
    (principal : value t (pool+48) = a.pool+d)
    (extra : value t (pool+64) = a.surplus+z)
    (revision : (t.readU64 (pool+80)).toNat = a.sequence+1) :
    Image t l pool (LaneCashBacking.post a d k z) :=
  ⟨active,fees,settlement,counter,principal,extra,revision⟩

theorem result (layout : Layout ctx l pool) (h : Reads s ctx l pool a d f)
    (shift : CollectLedger.Shift s t l (charge d f)) (ready : Ready t ctx l pool a d f)
    (posted : CollectPost.Posted t u pool (ctx+160) (UInt64.ofNat (a.sequence+1)))
    (count : a.sequence+1 < 2^64) (ok : a.ledger.sequence+1 < 2^64) :
    Output s (next u l a) l pool (LaneCashBacking.apply a d f) := by
  obtain ⟨frame,principal,residual,revision⟩ := LaneCashCounters.keep layout a u
  have endPos := layout.last
  have ledger (k : Nat) (hi : k ≤ 60) :
      (next u l a).readU64 (l+UInt64.ofNat k) = t.readU64 (l+UInt64.ofNat k) := by
    have g : (l+UInt64.ofNat k).toNat = l.toNat+k := u64_add_ofNat_toNat_noWrap (by omega)
    exact (MemBytes.readU64_of_mem_eq (by omega) (fun j _ _ => frame j (.inl (by omega)))).trans
      (stable layout posted k (by omega))
  have active : (t.readU64 (l+44)).toNat = a.ledger.active - charge d f :=
    Nat.eq_sub_of_add_eq (shift.active.trans h.active)
  refine ⟨assembled l pool a d (charge d f) (dust d f) (next u l a) ?_ ?_ ?_ ?_ ?_ ?_ ?_,?_,posted.level.trans shift.level,?_⟩
  · exact (congrArg UInt64.toNat (ledger 44 (by decide))).trans active
  · exact (congrArg UInt64.toNat ((ledger 52 (by decide)).trans shift.stable)).trans h.fees
  · exact (congrArg UInt64.toNat (ledger 60 (by decide))).trans
      (shift.settlement.trans (congrArg (· + charge d f) h.allocated))
  · rw [next,SvmState.readU64_writeU64_same]
    exact Nat.mod_eq_of_lt ok
  · exact principal.trans (posted.principal.trans ready.principal)
  · exact residual.trans (posted.dust.trans ready.residual)
  · rw [revision,posted.revision]
    exact Nat.mod_eq_of_lt count
  · intro j one two three
    exact (frame j (by omega)).trans ((posted.keep j three).trans (shift.keep j one (by omega)))
  · rw [next,wordTrace,posted.quiet,shift.quiet]

end Program.LaneCashPosted
