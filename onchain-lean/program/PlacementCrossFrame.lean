import PlacementCrossSetup
import PlacementExposure

namespace Program.PlacementCrossFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSearch CollectTable CollectView CollectRows CollectSite
open PlacementAppend (Balance)
open Portfolio (Row)

variable {b : Book} {s t u : SvmState} {keys next : List Key}
    {xs ys : List Row} {flag : Bool} {n : Nat}

structure State (b : Book) (s : SvmState) (keys : List Key) (xs : List Row) (flag : Bool) : Prop where
  site : Site s b.ctx b.p b.e b.c b.m b.xs keys
  sums : Balance s (b.ctx+160) xs
  restricted : (s.readU64 (b.ctx+16) != 0) = flag

/-- Keep the entire header except the restriction flag and witness mask.
The 96 bytes after the header are the pricing accumulator. -/
structure Frame (b : Book) (s t : SvmState) (n : Nat) : Prop where
  level : t.stackSp.toNat+n = s.stackSp.toNat
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    (j.toNat < b.ctx.toNat+16 ∨ b.ctx.toNat+24 ≤ j.toNat) →
    (j.toNat < b.ctx.toNat+32 ∨ b.ctx.toNat+40 ≤ j.toNat) →
    (j.toNat < b.ctx.toNat+160 ∨ b.ctx.toNat+256 ≤ j.toNat) → t.mem j = s.mem j
  trace : traceOf t = traceOf s

theorem Frame.follow {m : Nat} (a : Frame b s t n) (c : Frame b t u m) :
    Frame b s u (n+m) := by
  have := a.level
  have := c.level
  exact ⟨by omega,fun j ge x y z => (c.keep j (by omega) x y z).trans (a.keep j ge x y z),
    c.trace.trans a.trace⟩

theorem Frame.lookup (h : Effect s t b.ctx n) : Frame b s t n :=
  ⟨h.level,fun j ge _ mask _ => h.keep j ge mask,h.trace⟩

theorem Frame.stable (h : Frame b s t n) (lo : s.stackSp.toNat ≤ b.ctx.toNat)
    (hi : b.ctx.toNat+256 ≤ 0x400000000) : Stable s t :=
  fun j ge => h.keep j (by omega) (by omega) (by omega) (by omega)

theorem Frame.word (h : Frame b s t n) (lo : s.stackSp.toNat ≤ b.ctx.toNat)
    (hi : b.ctx.toNat+256 ≤ 0x400000000) (off : Ptr)
    (ok : off.toNat ≤ 8 ∨ off.toNat = 24 ∨ off.toNat = 152) :
    t.readU64 (b.ctx+off) = s.readU64 (b.ctx+off) := by
  have pos : (b.ctx+off).toNat = b.ctx.toNat+off.toNat := u64_add_toNat_noWrap (by omega)
  exact MemBytes.readU64_of_mem_eq (by omega)
    (fun j ge lt => h.keep j (by omega) (by omega) (by omega) (by omega))

theorem move (site : Site s b.ctx b.p b.e b.c b.m b.xs keys)
    (hi : b.ctx.toNat+256 ≤ 0x400000000) (fr : Frame b s t n) (v : View t b.ctx b.xs next) :
    Site t b.ctx b.p b.e b.c b.m b.xs next := by
  have lo := site.view.lo
  have stable := fr.stable lo hi
  have id : t.readU64 b.ctx = s.readU64 b.ctx := by simpa using fr.word lo hi 0 (by decide)
  have pos : (b.ctx+40).toNat = b.ctx.toNat+40 := u64_add_ofNat_toNat_noWrap (k:=40) (by omega)
  refine ⟨v,?_,?_,?_,FundEvent.move site.margin (fun j ge _ =>
    stable j (Nat.le_trans site.above ge)),site.size,site.above⟩
  · rw [id];exact CollectProgress.held stable site.id
  · rw [fr.word lo hi 8 (by decide)];exact CollectProgress.held stable site.domain
  · exact site.time.preserved (by omega) (fun j ge lt =>
      fr.keep j (by omega) (by omega) (by omega) (by omega))

theorem preserve (site : Site s b.ctx b.p b.e b.c b.m b.xs keys)
    (hi : b.ctx.toNat+256 ≤ 0x400000000) (fr : Frame b s t n)
    (mask : t.readU64 (b.ctx+32) = s.readU64 (b.ctx+32)) :
    Site t b.ctx b.p b.e b.c b.m b.xs keys := by
  have v := site.view
  have lo := v.lo
  have := fr.level
  apply move site hi fr
  exact ⟨by omega,v.hi,by rw [fr.word lo hi 152 (by decide)];exact unchanged (fr.stable lo hi) v.tab,
    by rw [fr.word lo hi 24 (by decide)];exact v.size,v.cap,v.distinct,
    by rw [mask];exact v.tracked,v.known⟩

theorem pos (hi : b.ctx.toNat+256 ≤ 0x400000000) :
    (b.ctx+160).toNat = b.ctx.toNat+160 :=
  u64_add_ofNat_toNat_noWrap (k:=160) (by omega)

theorem retained (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (old : Balance s (b.ctx+160) xs)
    (same : ∀ j : Ptr, b.ctx.toNat+160 ≤ j.toNat → t.mem j = s.mem j) :
    Balance t (b.ctx+160) xs := by
  have p := pos hi
  have q : (b.ctx+160+48).toNat = b.ctx.toNat+208 := by
    rw [u64_add_toNat_noWrap (by change (b.ctx+160).toNat+48 < 2^64;omega),p];rfl
  exact ⟨(WideMemory.unchanged (by unfold WideMemory.Fits;omega)
      (fun j ge _ => same j (by omega))).trans old.weighted,
    (WideMemory.unchanged (by unfold WideMemory.Fits;omega)
      (fun j ge _ => same j (by omega))).trans old.debit⟩

theorem lookup (h : State b s keys xs flag) (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (fr : Effect s t b.ctx n) (v : View t b.ctx b.xs next) :
    State b t next xs flag := by
  have lo := h.site.view.lo
  have a : (b.ctx+16).toNat = b.ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have eq : t.readU64 (b.ctx+16) = s.readU64 (b.ctx+16) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => fr.keep j (by omega) (by omega))
  exact ⟨move h.site hi (Frame.lookup fr) v,retained hi h.sums
    (fun j ge => fr.keep j (by omega) (by omega)),by rw [eq];exact h.restricted⟩

theorem update (site : Site s b.ctx b.p b.e b.c b.m b.xs keys)
    (hi : b.ctx.toNat+256 ≤ 0x400000000) (fr : PlacementArea.Frame s t (b.ctx+160))
    (old : (s.readU64 (b.ctx+16) != 0) = flag) (out : Balance t (b.ctx+160) ys) :
    State b t keys ys flag ∧ Frame b s t 0 := by
  have p := pos hi
  have keep (off : Ptr) (small : off.toNat ≤ 32) :
      t.readU64 (b.ctx+off) = s.readU64 (b.ctx+off) := by
    have atPos : (b.ctx+off).toNat = b.ctx.toNat+off.toNat := u64_add_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j _ lt => fr.keep j (.inl (by omega)))
  have frame : Frame b s t 0 :=
    ⟨by rw [fr.level];rfl,fun j _ _ _ ex => fr.keep j (by omega),fr.quiet⟩
  exact ⟨⟨preserve site hi frame (keep 32 (by decide)),out,
    by rw [keep 16 (by decide)];exact old⟩,frame⟩

theorem mark (h : State b s keys xs flag) (hi : b.ctx.toNat+256 ≤ 0x400000000) :
    let t := s.writeU64 (b.ctx+16) 1
    State b t keys xs true ∧ Frame b s t 0 := by
  intro t
  have a : (b.ctx+16).toNat = b.ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have c : (b.ctx+32).toNat = b.ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  have keep (j : Ptr) (ex : j.toNat < b.ctx.toNat+16 ∨ b.ctx.toNat+24 ≤ j.toNat) :
      t.mem j = s.mem j := MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  have frame : Frame b s t 0 := ⟨rfl,fun j _ ex _ _ => keep j ex,rfl⟩
  have mask : t.readU64 (b.ctx+32) = s.readU64 (b.ctx+32) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => keep j (.inr (by omega)))
  exact ⟨⟨preserve h.site hi frame mask,retained hi h.sums (fun j ge => keep j (by omega)),
    by unfold t;rw [SvmState.readU64_writeU64_same];rfl⟩,frame⟩

end Program.PlacementCrossFrame
