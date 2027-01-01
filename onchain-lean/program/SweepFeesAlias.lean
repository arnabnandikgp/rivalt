import SweepFeesRule
import StartInput

namespace Program.SweepFeesAlias
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open SweepFeesRule (Bundle)
variable {s : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {rt : StartRule.Runtime} {b : Bundle}

/-- The nested ranges compare precisely the earlier slots. -/
theorem comparisons : SweepFeesRule.distinct b = true ↔
    BankAlias.Distinct (OrderInput.name b.list) 15 := by
  simp only [SweepFeesRule.distinct,List.all_eq_true,List.mem_range,bne_iff_ne,
    BankAlias.Distinct]

theorem distinct (h : StartInput.Input s p len xs rt b.list) :
    SweepFeesRule.distinct b = true ↔ ∀ i, i < 15 → (BankTable.descriptor xs i).isDup = false := by
  have count : 15 = xs.length := h.count
  rw [comparisons,count]
  exact (BankAlias.distinct h.canonical).symm

theorem nodup (d : SweepFeesRule.distinct b = true) :
    [b.c0.raw.account.key,b.c1.raw.account.key,b.c2.raw.account.key,b.c3.raw.account.key].Nodup := by
  have h := comparisons.mp d
  simp only [List.nodup_cons,List.mem_cons,List.not_mem_nil,or_false,not_or,List.nodup_nil,
    and_true]
  exact ⟨⟨h 12 (by decide) 11 (by decide),h 13 (by decide) 11 (by decide),
      h 14 (by decide) 11 (by decide)⟩,
    ⟨h 13 (by decide) 12 (by decide),h 14 (by decide) 12 (by decide)⟩,
    h 14 (by decide) 13 (by decide),id⟩

end Program.SweepFeesAlias
