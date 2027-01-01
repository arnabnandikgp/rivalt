import CancelKeeperAdd
import CancelKeeperWalk
import PlacementCrossVisit

namespace Program.CancelWalkFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSerialized (slot)
open CollectRows (Book Ordered)
open Portfolio (Row)
open PlacementCrossSnapshot (Quote Located Mapped marks)
open PlacementCrossVisit (ordinal)
open PlacementCrossPosition (valid)
open PlacementPreview (sound)
open PlacementCrossFrame (pos)
open CancelHealth (exposed)
open CancelKeeperBalance (Balance)
open CollectSequence (bind refused)

variable {b : Book} {s t u : SvmState} {keys next : List Key} {xs ys : List Row}
    {cash i n k : Nat} {bad : Bool} {risk : Raw} {a : Ptr}

open CollectSearch CollectTable CollectView CollectSite

/-- Snapshot lookup has a fixed cost. The position check uses at most
another 48 bytes. Only the stack under the caller's frame can change. -/
structure Effect (b : Book) (s t : SvmState) (n : Nat) : Prop where
  lower : t.stackSp.toNat ≤ s.stackSp.toNat
  cost : s.stackSp.toNat ≤ t.stackSp.toNat+n
  keep : ∀ j : Ptr, b.ctx.toNat+256 ≤ j.toNat → t.mem j = s.mem j
  trace : traceOf t = traceOf s

theorem Effect.follow (a : Effect b s t n) (c : Effect b t u k) :
    Effect b s u (n+k) := by
  have := a.cost
  have := c.cost
  exact ⟨Nat.le_trans c.lower a.lower,by omega,fun j ge => (c.keep j ge).trans (a.keep j ge),
    c.trace.trans a.trace⟩

theorem Effect.stable (h : Effect b s t n) (hi : b.ctx.toNat+256 ≤ 0x400000000) :
    Stable s t := fun j ge => h.keep j (by omega)

structure State (b : Book) (s : SvmState) (keys : List Key) (cash : Nat) (xs : List Row)
    (bad : Bool) : Prop where
  site : Site s b.ctx b.p b.e b.c b.m b.xs keys
  sums : Balance s (b.ctx+160) cash xs
  order : (s.readU64 (b.ctx+16) != 0) = bad
  seen : (s.readU64 (b.ctx+80) != 0) = exposed xs

theorem retain (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (old : Balance s (b.ctx+160) cash xs)
    (same : ∀ j : Ptr, b.ctx.toNat+160 ≤ j.toNat → t.mem j = s.mem j) :
    Balance t (b.ctx+160) cash xs := by
  have p := pos hi
  have q : (b.ctx+160+48).toNat = b.ctx.toNat+208 := by
    rw [u64_add_toNat_noWrap (by change (b.ctx+160).toNat+48 < 2^64;omega),p];rfl
  exact ⟨(WideMemory.unchanged (by unfold WideMemory.Fits;omega)
      (fun j ge _ => same j (by omega))).trans old.weighted,
    (WideMemory.unchanged (by unfold WideMemory.Fits;omega)
      (fun j ge _ => same j (by omega))).trans old.net⟩

theorem lookup (h : State b s keys cash xs bad) (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (fr : CollectView.Effect s t b.ctx n) (v : View t b.ctx b.xs next) :
    State b t next cash xs bad ∧ Effect b s t n := by
  have lo := h.site.view.lo
  have a : (b.ctx+16).toNat = b.ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have c : (b.ctx+80).toNat = b.ctx.toNat+80 := u64_add_ofNat_toNat_noWrap (k:=80) (by omega)
  have eq : t.readU64 (b.ctx+16) = s.readU64 (b.ctx+16) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => fr.keep j (by omega) (by omega))
  have flag : t.readU64 (b.ctx+80) = s.readU64 (b.ctx+80) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => fr.keep j (by omega) (by omega))
  have := fr.level
  exact ⟨⟨PlacementCrossFrame.move h.site hi (.lookup fr) v,retain hi h.sums
    (fun j ge => fr.keep j (by omega) (by omega)),by rw [eq];exact h.order,
    by rw [flag];exact h.seen⟩,by omega,by omega,fun j ge => fr.keep j (by omega) (by omega),fr.trace⟩

/-- The two flags bracket the clock. Writing either must preserve the
clock, witness bitmap and the pointer to the original account list. -/
def Header (b : Book) (s t : SvmState) :=
  ∀ j : Ptr, b.ctx.toNat ≤ j.toNat → j.toNat < b.ctx.toNat+160 →
    (j.toNat < b.ctx.toNat+16 ∨ b.ctx.toNat+24 ≤ j.toNat) →
    (j.toNat < b.ctx.toNat+80 ∨ b.ctx.toNat+88 ≤ j.toNat) → t.mem j = s.mem j

theorem preserve (site : Site s b.ctx b.p b.e b.c b.m b.xs keys)
    (hi : b.ctx.toNat+256 ≤ 0x400000000) (fr : Effect b s t n) (same : Header b s t) :
    Site t b.ctx b.p b.e b.c b.m b.xs keys := by
  have stable := fr.stable hi
  have v := site.view
  have keep (off : Ptr) (ok : off.toNat ≤ 8 ∨ off.toNat = 24 ∨ off.toNat = 32 ∨ off.toNat = 152) :
      t.readU64 (b.ctx+off) = s.readU64 (b.ctx+off) := by
    have atPos : (b.ctx+off).toNat = b.ctx.toNat+off.toNat := u64_add_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega)
      (fun j ge lt => same j (by omega) (by omega) (by omega) (by omega))
  have id : t.readU64 b.ctx = s.readU64 b.ctx := by simpa using keep 0 (by decide)
  have time : (b.ctx+40).toNat = b.ctx.toNat+40 := u64_add_ofNat_toNat_noWrap (k:=40) (by omega)
  refine ⟨⟨Nat.le_trans fr.lower v.lo,v.hi,?_,?_,v.cap,v.distinct,?_,v.known⟩,?_,?_,?_,
    FundEvent.move site.margin (fun j ge _ => stable j (Nat.le_trans site.above ge)),
    site.size,site.above⟩
  · rw [keep 152 (by decide)];exact unchanged stable v.tab
  · rw [keep 24 (by decide)];exact v.size
  · rw [keep 32 (by decide)];exact v.tracked
  · rw [id];exact CollectProgress.held stable site.id
  · rw [keep 8 (by decide)];exact CollectProgress.held stable site.domain
  · exact site.time.preserved (by omega)
      (fun j ge lt => same j (by omega) (by omega) (by omega) (by omega))

end Program.CancelWalkFrame
