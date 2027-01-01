import CancelWalkFrame

namespace Program.CancelWalkFlags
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
open CancelWalkFrame (Effect State)

open CancelWalkFrame (preserve retain)
open CollectSite (Site)

/-- Commit the exposure bit only after the row has been validated.
The running balance already includes that row. -/
theorem seen (site : Site s b.ctx b.p b.e b.c b.m b.xs keys)
    (hi : b.ctx.toNat+256 ≤ 0x400000000) (order : (s.readU64 (b.ctx+16) != 0) = bad)
    (acc : Balance s (b.ctx+160) cash xs) :
    let t := s.writeU64 (b.ctx+80) (if exposed xs then 1 else 0)
    State b t keys cash xs bad ∧ Effect b s t 0 := by
  intro t
  have a : (b.ctx+16).toNat = b.ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have c : (b.ctx+80).toNat = b.ctx.toNat+80 := u64_add_ofNat_toNat_noWrap (k:=80) (by omega)
  have keep (j : Ptr) (ex : j.toNat < b.ctx.toNat+80 ∨ b.ctx.toNat+88 ≤ j.toNat) :
      t.mem j = s.mem j := MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  have fr : Effect b s t 0 := ⟨Nat.le_refl _,Nat.le_refl _,fun j ge => keep j (by omega),rfl⟩
  have ord : t.readU64 (b.ctx+16) = s.readU64 (b.ctx+16) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j _ lt => keep j (by omega))
  refine ⟨⟨preserve site hi fr (fun j _ _ _ ex => keep j ex),
    retain hi acc (fun j ge => keep j (by omega)),by rw [ord,order],?_⟩,fr⟩
  unfold t
  rw [SvmState.readU64_writeU64_same]
  cases exposed xs <;> rfl

theorem mark (h : State b s keys cash xs bad) (hi : b.ctx.toNat+256 ≤ 0x400000000) :
    let t := s.writeU64 (b.ctx+16) 1
    State b t keys cash xs true ∧ Effect b s t 0 := by
  intro t
  have a : (b.ctx+16).toNat = b.ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have c : (b.ctx+80).toNat = b.ctx.toNat+80 := u64_add_ofNat_toNat_noWrap (k:=80) (by omega)
  have keep (j : Ptr) (ex : j.toNat < b.ctx.toNat+16 ∨ b.ctx.toNat+24 ≤ j.toNat) :
      t.mem j = s.mem j := MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  have fr : Effect b s t 0 := ⟨Nat.le_refl _,Nat.le_refl _,fun j ge => keep j (by omega),rfl⟩
  have flag : t.readU64 (b.ctx+80) = s.readU64 (b.ctx+80) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => keep j (by omega))
  exact ⟨⟨preserve h.site hi fr (fun j _ _ ex _ => keep j ex),
    retain hi h.sums (fun j ge => keep j (by omega)),
    by unfold t;rw [SvmState.readU64_writeU64_same];rfl,by rw [flag,h.seen]⟩,fr⟩

theorem update (site : Site s b.ctx b.p b.e b.c b.m b.xs keys)
    (hi : b.ctx.toNat+256 ≤ 0x400000000) (fr : PlacementArea.Frame s t (b.ctx+160))
    (old : (s.readU64 (b.ctx+16) != 0) = bad) :
    Site t b.ctx b.p b.e b.c b.m b.xs keys ∧ (t.readU64 (b.ctx+16) != 0) = bad ∧
      Effect b s t 0 := by
  have p := pos hi
  have a : (b.ctx+16).toNat = b.ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have frame : Effect b s t 0 := ⟨by rw [fr.level];exact Nat.le_refl _,
    by rw [fr.level];exact Nat.le_refl _,fun j ge => fr.keep j (by omega),fr.quiet⟩
  have ord : t.readU64 (b.ctx+16) = s.readU64 (b.ctx+16) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j _ lt => fr.keep j (by omega))
  exact ⟨preserve site hi frame (fun j _ lt _ _ => fr.keep j (by omega)),by rw [ord,old],frame⟩

/-- A pair of equal market identifiers marks the prefix invalid too.
The executable defers this refusal until after visiting the other rows. -/
def disorder (b : Book) : Nat → Bool
  | 0 => false
  | i+1 => decide (RiskWire.marketAt b.m i ≥ RiskWire.marketAt b.m (i+1))

theorem ordered : disorder b i = false ↔ Ordered b i := by
  cases i with
  | zero => simp [disorder,Ordered]
  | succ i => simp [disorder,Ordered,ge_iff_le,UInt32.le_iff_toNat_le,UInt32.lt_iff_toNat_lt]

def check (ctx p j : Ptr) : SolanaM Unit := do
  if j > 0 then
    if (← loadU32 (p-96) 0) >= (← loadU32 p 0) then storeU64 ctx 16 1

theorem checked (h : State b s keys cash xs bad) (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (cap : i < 16) :
    ∃ t, check b.ctx (slot b.p i) (ordinal i) s = .ok () t ∧
      State b t keys cash xs (bad || disorder b i) ∧ Effect b s t 0 := by
  have stay : Effect b s s 0 := ⟨Nat.le_refl _,Nat.le_refl _,fun _ _ => rfl,rfl⟩
  cases i with
  | zero => exact ⟨s,rfl,by simpa [disorder] using h,stay⟩
  | succ i =>
    have prev := CollectDirectory.index h.site.margin h.site.size (i := i) (by omega)
    have cur := CollectDirectory.index h.site.margin h.site.size cap
    have offset : slot b.p (i+1) - 96 = slot b.p i := by
      rw [slot,slot,show 154+96*(i+1) = 154+96*i+96 by omega,UInt64.ofNat_add,
        ← UInt64.add_assoc,show UInt64.ofNat 96 = 96 by rfl,UInt64.add_sub_cancel]
    have gt : ordinal (i+1) > 0 := by
      rw [ordinal,gt_iff_lt,UInt64.lt_iff_toNat_lt,UInt64.toNat_zero,UInt64.toNat_ofNat',
        Nat.mod_eq_of_lt (by omega)];omega
    rw [check,ite_eq_left gt,offset,bind (RouteRule.intLoad ..),bind (RouteRule.intLoad ..),
      UInt64.add_zero,UInt64.add_zero,prev,cur,disorder]
    split
    · rename_i fail
      obtain ⟨out,fr⟩ := mark h hi
      exact ⟨_,rfl,by simpa [fail] using out,fr⟩
    · rename_i pass
      exact ⟨s,rfl,by simpa [pass] using h,stay⟩

end Program.CancelWalkFlags
