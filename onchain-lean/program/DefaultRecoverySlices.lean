import DefaultPendingSlices
import DefaultRecoveryPlan
import AdlPermitBytes

namespace Program.DefaultRecoverySlices
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultRecoveryRule
open DefaultRecoveryWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultRecoveryWire (ptrs)
open AdlPermitFields (Data Width)
open CollectSequence (bind)
variable {slot : UInt64} {d : Ptr}
open AdlPermitRule (address mid)
open DefaultPendingSlices (slice)
open AdlPermitBytes (encoding split)
open DefaultRecoveryPlan (admitCase)

theorem scope (h : admitCase rt slot msg b rest) :
    (b.e.raw.data.drop 10).take 44 = address b.d ++ mid (common b) ++ field b.risk.raw 222 8 := by
  have w := DefaultRecoveryHeader.width h.2.2.1
  have e : 198 ≤ b.e.raw.data.length := w.e
  have risk : 243 ≤ b.risk.raw.data.length := w.risk
  obtain ⟨_,domain,_,market,epoch,_⟩ := h.2.2.2.1.2.2.1.2
  simp only [common] at domain epoch
  rw [split _ 10 32 12,split _ (10+32) 4 8,List.append_assoc]
  change field b.e.raw 10 32 ++ (field b.e.raw 42 4 ++ field b.e.raw 46 8) = _
  have same : field b.e.raw 46 8 = field b.risk.raw 222 8 := by
    rw [← AdlPermitPageData.wordBytes (by omega),← AdlPermitPageData.wordBytes (by omega),epoch]
  rw [encoding (by omega),domain,same]
  exact congrArg _ (congrArg (· ++ _) market)

theorem account (h : admitCase rt slot msg b rest) :
    (b.e.raw.data.drop 62).take 32 = address b.ip := by
  have e : 198 ≤ b.e.raw.data.length := (DefaultRecoveryHeader.width h.2.2.1).e
  have src := h.2.2.2.1.2.2.2.1.2.2
  simp only [common] at src
  change field b.e.raw 62 32 = _
  rw [encoding (by omega),src]
  rfl

theorem sequencePart {a : Raw} (w : 243 ≤ a.data.length) :
    ((updated a).drop 230).take 8 = sequence a := by
  refine slice (a.data.take 213 ++ [2] ++ revision a ++ field a 222 8)
    (a.data.drop 238) ?_ (width ..) ?_
  · simp [width,revision,field];omega
  · simp only [updated,List.append_assoc]

theorem revisionPart {a : Raw} (w : 243 ≤ a.data.length) :
    ((updated a).drop 214).take 8 = revision a := by
  refine slice (a.data.take 213 ++ [2])
    (field a 222 8 ++ sequence a ++ a.data.drop 238) ?_ (width ..) ?_
  · simp;omega
  · simp only [updated,List.append_assoc]

end Program.DefaultRecoverySlices
