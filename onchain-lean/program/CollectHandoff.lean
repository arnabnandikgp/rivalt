import CollectGate

namespace Program.CollectHandoff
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
open CashAccountsRead
open CollectAllocate
open CollectBoot CollectBudgetPass CollectBefore

/-! The second pass starts with a zero paid prefix. Preserve the
three root pointers, original account region and the incoming trace. -/
variable {b : Book} {s t y : SvmState} {i j k n : Nat} {rows : List Row}
    {x : Row} {used : List Key}
variable {p : Slots} {amount count : Ptr} {u : SvmState} {a : Int}
    {payments : List Collection}

theorem fixed (pre : Before s t u p b amount rows a payments)
    (h : Occupied s p b count) :
    Pointers u b.ctx p ∧ value u (b.ctx+128) = 0 ∧ u.readU64 (b.ctx+144) = 0 ∧
    Stable s u ∧ traceOf u = traceOf s := by
  obtain ⟨start,_,_,mem⟩ := pre
  have src := h.inputs
  have space := src.space
  have max : positions b ≤ 16 := src.cap
  have lo := start.site.view.lo
  have hi := src.low
  have addr : b.ctx.toNat + 1440 = s.stackSp.toNat := by
    rw [src.ctx];exact CollectAllocate.position (by omega)
  have pos (i : Nat) (cap : i < positions b) :
      (cell b i).toNat = b.ctx.toNat+(160+80*i) :=
    u64_add_ofNat_toNat_noWrap (by omega)
  have keep (j : Ptr) (ge : b.ctx.toNat ≤ j.toNat)
      (region : j.toNat < b.ctx.toNat+24 ∨
        b.ctx.toNat+128 ≤ j.toNat ∧ j.toNat < b.ctx.toNat+160 ∨ 0x400000000 ≤ j.toNat) :
      u.mem j = t.mem j := by
    refine mem.keep j (by omega) ⟨by omega,by omega,?_⟩
    intro k lt
    have off := pos k lt
    unfold inSpanNat
    omega
  have word (off : Ptr) (range : off.toNat ≤ 16 ∨ off.toNat = 144) :
      u.readU64 (b.ctx+off) = t.readU64 (b.ctx+off) := by
    have x : (b.ctx+off).toNat = b.ctx.toNat+off.toNat := u64_add_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => keep j (by omega) (by omega))
  have x : (b.ctx+128).toNat = b.ctx.toNat+128 := u64_add_ofNat_toNat_noWrap (k := 128) (by omega)
  have paid : value u (b.ctx+128) = value t (b.ctx+128) :=
    WideMemory.unchanged (by unfold Fits;omega) (fun j ge lt => keep j (by omega) (by omega))
  have id : u.readU64 b.ctx = t.readU64 b.ctx := by simpa using word 0 (by decide)
  exact ⟨⟨id.trans start.pointers.program,(word 8 (by decide)).trans start.pointers.domain,
      (word 16 (by decide)).trans start.pointers.margin⟩,paid.trans start.empty.prefixPaid,
    (word 144 (by decide)).trans start.empty.charged,fun j ge =>
      (keep j (by omega) (.inr (.inr ge))).trans (start.frame.keep j (by omega)),
    mem.trace.trans start.frame.trace⟩

end Program.CollectHandoff
