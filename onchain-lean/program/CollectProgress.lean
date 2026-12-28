import CollectSite

namespace Program.CollectProgress
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath
open CollectSequence
open CollectState
open CollectRiskFind CollectSerialized CollectPortfolio
open CollectSite Portfolio WideMemory
open WideDivide (pack)

/-! Carry the next row's inputs through a full preparation. The three
running totals, witness mask and settled row have disjoint regions. -/
structure SlotData (s : SvmState) (r : Ptr) (x : Row) : Prop where
  checkpoint : value s r = pack (settled x).checkpoint
  trade : value s (r+16) = pack (settled x).trading
  funding : value s (r+32) = pack (settled x).funding
  debt : value s (r+48) = pack (due x)

structure Step (s y : SvmState) (ctx p r : Ptr) (e : Env) (c : Context) (m : Raw)
    (xs : List Raw) (used : List Key) (keys : RiskWire.Keys) (z : Sums) (x : Row) : Prop where
  site : Site y ctx p e c m xs (keys.risk :: keys.state :: used)
  data : SlotData y r x
  sums : StoredSums y ctx (CollectPortfolio.add z x)
  level : y.stackSp.toNat+256+(if x.leg.q = 0 then 0 else 48) = s.stackSp.toNat
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → ¬inSpanNat r 64 j →
    (j.toNat < ctx.toNat+32 ∨ ctx.toNat+40 ≤ j.toNat) →
    (j.toNat < ctx.toNat+80 ∨ ctx.toNat+128 ≤ j.toNat) → y.mem j = s.mem j
  trace : traceOf y = traceOf s

variable {s t y : SvmState} {ctx p r : Ptr} {f : Found} {keys : RiskWire.Keys}
    {e : Env} {c : Context} {m st risk : Raw} {xs : List Raw} {used : List Key}
    {dir : RiskWire.Directory} {i n : Nat} {z : Sums}
variable {x : Row}

theorem held {a : Ptr} {k : Key} (fr : Stable s t) (h : Address.Stored (input s) a k) :
    Address.Stored (input t) a k :=
  ⟨h.above,FundEvent.move h.bytes (fun j ge _ => fr j (Nat.le_trans h.above ge))⟩

theorem updated (v : View t ctx xs used) (room : RowSpace s ctx r z)
    (done : CollectFold.Output t y ctx r x (CollectPortfolio.add z x)) : View y ctx xs used := by
  have lo := v.lo
  have hi := v.hi
  have level := done.level
  have start := room.lo
  have stop := room.hi
  have stable : Stable t y := fun j ge =>
    done.keep j (by omega) (by unfold inSpanNat;omega) (.inr (by omega))
  have word (off : Ptr) (ok : off.toNat ≤ 32 ∨ off.toNat = 152) :
      y.readU64 (ctx+off) = t.readU64 (ctx+off) := by
    have pos : (ctx+off).toNat = ctx.toNat+off.toNat := u64_add_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega)
      (fun j ge lt => done.keep j (by omega) (by unfold inSpanNat;omega) (by omega))
  exact ⟨by omega,hi,by rw [word 152 (by decide)];exact unchanged stable v.tab,
    by rw [word 24 (by decide)];exact v.size,v.cap,v.distinct,
    by rw [word 32 (by decide)];exact v.tracked,v.known⟩

theorem row (src : Site s ctx p e c m xs used) (room : RowSpace s ctx r z)
    (found : Located s t ctx (slot p i) f keys xs used st risk)
    (done : CollectFold.Output t y ctx r x (CollectPortfolio.add z x)) :
    Step s y ctx p r e c m xs used keys z x := by
  have lo := src.view.lo
  have hi := src.view.hi
  have start := room.lo
  have stop := room.hi
  have first := found.effect.level
  have last := done.level
  have keep (j : Ptr) (ge : s.stackSp.toNat ≤ j.toNat) (ex : ¬ inSpanNat r 64 j)
      (mask : j.toNat < ctx.toNat+32 ∨ ctx.toNat+40 ≤ j.toNat)
      (outer : j.toNat < ctx.toNat+80 ∨ ctx.toNat+128 ≤ j.toNat) : y.mem j = s.mem j :=
    (done.keep j (by omega) ex outer).trans (found.effect.keep j ge mask)
  have stable : Stable s y := fun j ge =>
    keep j (by omega) (by unfold inSpanNat;omega) (.inr (by omega)) (.inr (by omega))
  have word (off : Ptr) (small : off.toNat ≤ 8) :
      y.readU64 (ctx+off) = s.readU64 (ctx+off) := by
    have pos : (ctx+off).toNat = ctx.toNat+off.toNat := u64_add_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt =>
      keep j (by omega) (by unfold inSpanNat;omega) (.inl (by omega)) (.inl (by omega)))
  have pos : (ctx+40).toNat = ctx.toNat+40 := u64_add_ofNat_toNat_noWrap (k := 40) (by omega)
  have more := src.above
  have id : y.readU64 ctx = s.readU64 ctx := by simpa using word 0 (by decide)
  refine ⟨⟨updated found.view room done,?_,?_,?_,?_,src.size,more⟩,
    ⟨done.checkpoint,done.trade,done.funding,done.debt⟩,done.sums,by omega,keep,
    done.trace.trans found.effect.trace⟩
  · rw [id];exact held stable src.id
  · rw [word 8 (by decide)];exact held stable src.domain
  · exact src.time.preserved (by omega) (fun j ge lt =>
      keep j (by omega) (by unfold inSpanNat;omega) (.inr (by omega)) (.inl (by omega)))
  · exact FundEvent.move src.margin (fun j ge _ => stable _ (by omega))

end Program.CollectProgress
