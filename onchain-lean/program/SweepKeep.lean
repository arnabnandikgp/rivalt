import SweepScratch

namespace Program.SweepKeep
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd CollectPayPaid CashAccountsRead CashEntry
open CollectFunding CollectPoolLocator WithdrawBuffers
variable {s t u base : SvmState} {ctx a r l cur : Ptr} {e : Env} {dir : RiskWire.Directory} {c : Context}
    {st out : Cross.Stage} {keys : RiskWire.Keys} {i total prior : Nat}
    {x : Row} {xs rows : List Row} {f : Custody.State} {d : Layout} {p : Slots} {b : Book}
    {entries : List Raw} {used : List Key}

open CollectAllocate SweepScratch WideMemory
variable (h : Retained s t ctx r) (gap : ctx.toNat+160 ≤ r.toNat)
    (room : r.toNat+80 ≤ 0x400000000)
include h gap room

theorem header (ptr : Pointers s ctx p) (sum : value s (ctx+80) = total) :
    Pointers t ctx p ∧ value t (ctx+80) = total := by
  have word (a : Ptr) (ge : ctx.toNat ≤ a.toNat) (le : a.toNat+8 ≤ ctx.toNat+24) :
      t.readU64 a = s.readU64 a :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j low high => h.keep j (by omega) (by omega) (by omega))
  have eight : (ctx+8).toNat = ctx.toNat+8 := u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have two : (ctx+16).toNat = ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have full : (ctx+80).toNat = ctx.toNat+80 := u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  refine ⟨⟨(word _ (by omega) (by omega)).trans ptr.program,
    (word _ (by omega) (by omega)).trans ptr.domain,(word _ (by omega) (by omega)).trans ptr.margin⟩,?_⟩
  rw [← sum]
  exact WideMemory.unchanged (by unfold Fits;omega)
    (fun j ge lt => h.keep j (by omega) (by omega) (by omega))

omit room in
theorem later (cell : SlotData s a x)
    (ge : r.toNat+80 ≤ a.toNat) (endAt : a.toNat+64 ≤ 0x400000000) :
    SlotData t a x := by
  have offset (k : Nat) (small : k ≤ 48) :
      value t (a+UInt64.ofNat k) = value s (a+UInt64.ofNat k) := by
    have off : (a+UInt64.ofNat k).toNat = a.toNat+k := u64_add_ofNat_toNat_noWrap (by omega)
    exact WideMemory.unchanged (by unfold Fits;omega)
      (fun j left right => h.keep j (by omega) (by omega) (by omega))
  have first : value t a = value s a := by simpa using offset 0 (by decide)
  exact ⟨first.trans cell.checkpoint,(offset 16 (by decide)).trans cell.trade,
    (offset 32 (by decide)).trans cell.funding,(offset 48 (by decide)).trans cell.debt⟩

end Program.SweepKeep
