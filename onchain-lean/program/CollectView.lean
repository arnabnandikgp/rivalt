import CollectTable

namespace Program.CollectView
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable

/-! Lookup scratch lives below the incoming stack pointer. Only the
used-key word may change above it. -/
structure View (s : SvmState) (ctx : Ptr) (xs : List Raw) (used : List Key) : Prop where
  lo : s.stackSp.toNat ≤ ctx.toNat
  hi : ctx.toNat+160 ≤ 0x400000000
  tab : Table s (s.readU64 (ctx+152)) xs
  size : (s.readU64 (ctx+24)).toNat = xs.length
  cap : xs.length ≤ 64
  distinct : (xs.map (·.account.key)).Nodup
  tracked : Tracked (s.readU64 (ctx+32)) xs used
  known : ∀ k ∈ used, ∃ a ∈ xs, a.account.key = k

structure Effect (s t : SvmState) (ctx : Ptr) (n : Nat) : Prop where
  level : t.stackSp.toNat+n = s.stackSp.toNat
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    (j.toNat < ctx.toNat+32 ∨ ctx.toNat+40 ≤ j.toNat) → t.mem j = s.mem j
  trace : traceOf t = traceOf s

variable {s t u : SvmState} {ctx q : Ptr} {xs : List Raw} {used : List Key}
    {k : Key} {i n : Nat}

theorem same (fr : Frame s t n) (ctx : Ptr) : Effect s t ctx n :=
  ⟨fr.level,fun j ge _ => fr.keep j ge,fr.trace⟩

theorem chain (a : Effect s t ctx i) (b : Effect t u ctx n) : Effect s u ctx (i+n) := by
  have one := a.level
  have two := b.level
  exact ⟨by omega,fun j ge ex => (b.keep j (by omega) ex).trans (a.keep j ge ex),
    b.trace.trans a.trace⟩

theorem Effect.above (fr : Effect s t ctx n)
    (lo : s.stackSp.toNat ≤ ctx.toNat) (hi : ctx.toNat+160 ≤ 0x400000000) : Stable s t :=
  fun j ge => fr.keep j (by omega) (.inr (by omega))

theorem transport (v : View s ctx xs used) (fr : Effect s t ctx n)
    {keys : List Key} (bits : Tracked (t.readU64 (ctx+32)) xs keys)
    (known : ∀ k ∈ keys, ∃ a ∈ xs, a.account.key = k) : View t ctx xs keys := by
  have l := v.lo
  have h := v.hi
  have depth := fr.level
  have pos : (ctx+24).toNat = ctx.toNat+24 := u64_add_ofNat_toNat_noWrap (k := 24) (by omega)
  have endPos : (ctx+152).toNat = ctx.toNat+152 :=
    u64_add_ofNat_toNat_noWrap (k := 152) (by omega)
  have size : t.readU64 (ctx+24) = s.readU64 (ctx+24) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j lo high => fr.keep j (by omega) (.inl (by omega)))
  have start : t.readU64 (ctx+152) = s.readU64 (ctx+152) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j lo _ => fr.keep j (by omega) (.inr (by omega)))
  exact ⟨by omega,h,by rw [start];exact unchanged (fr.above l h) v.tab,
    by rw [size];exact v.size,v.cap,v.distinct,bits,known⟩

theorem advance (v : View s ctx xs used) (fr : Frame s t n) : View t ctx xs used := by
  have l := v.lo
  have h := v.hi
  have pos : (ctx+32).toNat = ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  have mask : t.readU64 (ctx+32) = s.readU64 (ctx+32) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j lo _ => fr.keep j (by omega))
  exact transport v (same fr ctx) (by rw [mask];exact v.tracked) v.known

theorem marked (v : View s ctx xs used) (idx : Ptr) :
    Effect s (mark s ctx idx) ctx 0 := by
  have h := v.hi
  have pos : (ctx+32).toNat = ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  refine ⟨rfl,?_,rfl⟩
  intro j _ disjoint
  exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)

end Program.CollectView
