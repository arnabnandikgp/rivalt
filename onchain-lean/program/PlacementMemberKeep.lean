import PlacementTickCell

namespace Program.PlacementMemberKeep
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open TickAddress (buffer args search)
open TickSelect (derivePage findPage header)
open CollectSequence (bind refused)
open CollectView (View Effect)
open CollectTable (input)
open AccountImage (KeyAt)
variable {s t u v w : SvmState} {ctx r dst buf pid acc p a q : Ptr}
    {k : Key} {raw : Raw} {extra : List Raw} {prior : List Key}

open PlacementTickWindow (Below)
open TickOldCell (saved)
open TickPriorPage (loaded)
variable {n m : Nat}

/-- Outside scratch, the member image and its saved page pointer lie
after the lookup table's four words and below the end of the context. -/
structure Local (s t : SvmState) (ctx : Ptr) (n : Nat) : Prop where
  level : t.stackSp.toNat+n = s.stackSp.toNat
  trace : traceOf t = traceOf s
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    (j.toNat < ctx.toNat+240 ∨ ctx.toNat+424 ≤ j.toNat) → t.mem j = s.mem j

theorem chain (first : Local s t ctx n) (second : Local t u ctx m) :
    Local s u ctx (n+m) := by
  have a := first.level
  have b := second.level
  exact ⟨by omega,second.trace.trans first.trace,
    fun j ge away => (second.keep j (by omega) away).trans (first.keep j ge away)⟩

theorem below (f : Local s t ctx n) (lo : s.stackSp.toNat ≤ ctx.toNat) :
    Below s t ctx := by
  have a := f.level
  exact ⟨by omega,fun j ge => f.keep j (by omega) (.inr ge),f.trace⟩

theorem member (fr : TickMemberFrame.Frame s t (ctx+240) n)
    (hi : ctx.toNat+424 ≤ 0x400000000) : Local s t ctx n := by
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  exact ⟨fr.level,fr.quiet,fun j ge away => fr.keep j ge (by omega)⟩

theorem save (s : SvmState) (ctx r : Ptr) (hi : ctx.toNat+424 ≤ 0x400000000) :
    Local s (saved s ctx r) ctx 0 := by
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have dest : (ctx+240+19).toNat = (ctx+240).toNat+19 := u64_add_ofNat_toNat_noWrap (k:=19) (by omega)
  refine ⟨rfl,rfl,?_⟩
  intro j _ away
  exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)

theorem pointer (s : SvmState) (ctx a : Ptr) (hi : ctx.toNat+424 ≤ 0x400000000) :
    Local s (s.writeU64 (ctx+416) a) ctx 0 := by
  have dest : (ctx+416).toNat = ctx.toNat+416 := u64_add_ofNat_toNat_noWrap (k:=416) (by omega)
  refine ⟨rfl,rfl,?_⟩
  intro j _ away
  exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)

theorem view (pre : View s ctx extra prior) (hi : ctx.toNat+424 ≤ 0x400000000)
    (f : Local s t ctx n) : View t ctx extra prior := by
  have lo := pre.lo
  have a := f.level
  have same (offset : Nat) (limit : offset ≤ 152) :
      t.readU64 (ctx+UInt64.ofNat offset) = s.readU64 (ctx+UInt64.ofNat offset) := by
    have eq : (ctx+UInt64.ofNat offset).toNat = ctx.toNat+offset :=
      u64_add_ofNat_toNat_noWrap (by omega)
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j ge lt
    exact f.keep j (by omega) (.inl (by omega))
  have start : t.readU64 (ctx+152) = s.readU64 (ctx+152) := same 152 (by decide)
  have count : t.readU64 (ctx+24) = s.readU64 (ctx+24) := same 24 (by decide)
  have mask : t.readU64 (ctx+32) = s.readU64 (ctx+32) := same 32 (by decide)
  refine ⟨by omega,pre.hi,?_,by rw [count];exact pre.size,pre.cap,pre.distinct,
    by rw [mask];exact pre.tracked,pre.known⟩
  rw [start]
  exact CollectTable.unchanged (fun j ge => (below f lo).keep j (by omega)) pre.tab

end Program.PlacementMemberKeep
