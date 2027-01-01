import ReceiptMaterialEventDepth
import ReceiptMaterialEventSettlement

namespace Program.ReceiptMaterialEvent
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open ReceiptMaterialRule
open ReceiptMaterialWire
open ReceiptFinalWords
open ReceiptMaterialData (Width)
open FundBuffer (Source)
variable {s t u : SvmState} {b : Bundle} {q : Slots} {p : Ptr} {qty wt cash x : Pair}
open ReceiptMaterialEventInput (Sources Args)

theorem retain (src : Sources s q b) (trace : GovernEmit.Emits s t (removed b))
    (le : t.stackSp.toNat ≤ s.stackSp.toNat) : Sources t q b := by
  have frame : OwnerScratch.Below s t t.stackSp := ⟨rfl,trace.keep⟩
  have keep {p : Ptr} {xs : Bytes} (h : Source s p xs) : Source t p xs :=
    ⟨OwnerScratch.keepInput h.image h.above frame,Nat.le_trans le h.above⟩
  exact ⟨⟨Nat.le_trans le src.ip.above,OwnerScratch.keepInput src.ip.bytes src.ip.above frame⟩,
    ⟨Nat.le_trans le src.r.above,OwnerScratch.keepInput src.r.bytes src.r.above frame⟩,
    keep src.receipt,keep src.record,keep src.progress⟩

/-- The second event reads the same receipt, position key and committed progress
after the first log. Both logs live strictly below the account sources. -/
theorem logged (src : Sources s q b) (w : Width b) (ok : allowed b) (room : released b)
    (args : Args b qty wt cash x) (depth : 432 ≤ s.stackSp.toNat) :
    ∃ t u, ReceiptMaterial.removed q.ip q.ex q.r qty wt cash s = .ok () t ∧
      ReceiptMaterial.settled q.ip q.r q.g qty x t = .ok () u ∧
      GovernEmit.Emits s t (removed b) ∧ GovernEmit.Emits t u (settled b) := by
  obtain ⟨t,first,emitted⟩ := ReceiptMaterialEventRemoval.logged src w room args (by omega)
  have room1 : (184 : Ptr).toNat ≤ s.stackSp.toNat := by change 184 ≤ _;omega
  have level : t.stackSp.toNat = s.stackSp.toNat-184 := by
    rw [ReceiptMaterialEventDepth.depth (q:=q) first,u64_sub_toNat_noWrap room1]
    rfl
  have later := retain src emitted (by omega)
  obtain ⟨u,second,logged⟩ := ReceiptMaterialEventSettlement.logged later w ok room args (by omega)
  exact ⟨t,u,first,second,emitted,logged⟩

end Program.ReceiptMaterialEvent
