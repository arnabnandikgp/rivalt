import CollectReset

namespace Program.CollectStamp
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
open CollectProgress
open CollectSlot
open CollectGroup
open CollectRows
open CollectPrefix
open ObserveTime
open CollectReset

/-! The program writes count, mask and cursor before the clock.
The stamp fits exactly between the mask and the first total. -/
variable {s : SvmState} {ctx : Ptr} {c : RiskWire.Clock}

def fields (s : SvmState) (ctx cursor count : Ptr) :=
  ((s.writeU64 (ctx+24) count).writeU64 (ctx+32) 0).writeU64 (ctx+152) cursor

structure Header (t : SvmState) (ctx cursor count : Ptr) : Prop where
  size : t.readU64 (ctx+24) = count
  unused : t.readU64 (ctx+32) = 0
  start : t.readU64 (ctx+152) = cursor

theorem stored (s : SvmState) (cursor count : Ptr) (limit : ctx.toNat+160 ≤ 0x400000000) :
    let t := fields s ctx cursor count
    Header t ctx cursor count ∧
      ∀ j : Ptr, j.toNat < ctx.toNat+24 ∨ ctx.toNat+160 ≤ j.toNat → t.mem j = s.mem j := by
  have p : (ctx+24).toNat = ctx.toNat+24 := u64_add_ofNat_toNat_noWrap (k := 24) (by omega)
  have q : (ctx+32).toNat = ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  have r : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k := 152) (by omega)
  unfold fields
  refine ⟨⟨?_,?_,SvmState.readU64_writeU64_same ..⟩,?_⟩
  · repeat rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
    rw [SvmState.readU64_writeU64_same]
  · rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),
      SvmState.readU64_writeU64_same]
  · intro j ex
    repeat rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]

theorem clockLow {p : Ptr} (place : Place p) (s : SvmState) (j : Ptr)
    (below : j.toNat < p.toNat) : (stamp s p).mem j = s.mem j := by
  have fit := place.fits
  have p8 : (p+8).toNat = p.toNat+8 := u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have p16 : (p+16).toNat = p.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have p24 : (p+24).toNat = p.toNat+24 := u64_add_ofNat_toNat_noWrap (k := 24) (by omega)
  have p32 : (p+32).toNat = p.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  unfold stamp
  repeat rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]

theorem place (limit : ctx.toNat+160 ≤ 0x400000000) (align : ctx.toNat%8 = 0) :
    Place (ctx+40) := by
  have pos : (ctx+40).toNat = ctx.toNat+40 := u64_add_ofNat_toNat_noWrap (k := 40) (by omega)
  refine ⟨?_,?_,by omega,by omega⟩
  · intro eq;rw [eq,UInt64.toNat_zero] at pos;omega
  · change (ctx+40).toNat < 0x400000000
    omega

theorem Header.later {t : SvmState} {cursor count : Ptr}
    (h : Header s ctx cursor count) (limit : ctx.toNat+160 ≤ 0x400000000)
    (keep : ∀ j : Ptr, j.toNat < ctx.toNat+40 ∨ ctx.toNat+152 ≤ j.toNat → t.mem j = s.mem j) :
    Header t ctx cursor count := by
  have same (off : Ptr) (ok : off.toNat ≤ 32 ∨ off.toNat = 152) :
      t.readU64 (ctx+off) = s.readU64 (ctx+off) := by
    have pos : (ctx+off).toNat = ctx.toNat+off.toNat := u64_add_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => keep j (by omega))
  exact ⟨(same 24 (by decide)).trans h.size,(same 32 (by decide)).trans h.unused,
    (same 152 (by decide)).trans h.start⟩

end Program.CollectStamp
