import DefaultPendingBody
import DefaultPendingWrite

namespace Program.DefaultPendingMark
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultPendingRule
open DefaultPendingWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultPendingFields (Data Width)
open DefaultPendingPlan (admitCase)
open FundChunk (Chunk)
open CollectSequence (bind)
variable {slot : UInt64} {k : UInt8} {d : Ptr}
open DefaultPendingBody (Verified)
open GovernInput (Frame compose)
open WideMemory (Fits)
open DefaultPendingWrite (Extra)

theorem mark (im : Data s q b) (w : Width b) (h : Verified s t d slot b) :
    ∃ u, DefaultPending.mark (dataPtr q.risk) d t = .ok () u ∧
      (∃ n, Frame s u n) ∧ u.stackSp = t.stackSp ∧ Extra u d b slot := by
  obtain ⟨n,fr⟩ := h.frame
  have risk := (im.later fr).risk.bytes
  have cap := h.low
  have hi := h.high
  have := s.stackSp.toNat_lt
  have p16 : (d+16).toNat = d.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have clk : (d-40).toNat+40 = d.toNat := by
    rw [UInt64.toNat_sub_of_le]
    · rw [show (40:Ptr).toNat = 40 by rfl];omega
    · exact UInt64.le_iff_toNat_le.mpr (by change 40 ≤ d.toNat;omega)
  let price := t.readU64 (dataPtr q.risk+135)
  have hp : RiskWire.signed b.risk.raw.data 135 16 = ActivateProof.pair price
      (t.readU64 (dataPtr q.risk+143)) := ActivateBounds.signed risk 135 (by have := w.risk;omega)
  have high := ((CollectRates.price _ _).mpr ⟨hp ▸ h.bounds.1,hp ▸ h.bounds.2.1⟩).2.2
  have eq : (RiskWire.signed b.risk.raw.data 135 16 * Portfolio.quantum).toNat =
      price.toNat * (1000000:Ptr).toNat := by
    rw [hp,high,show (1000000:Ptr).toNat = 1000000 by rfl]
    simp only [ActivateProof.pair,UInt64.toNat_zero,Portfolio.quantum]
    split <;> omega
  have fit : Fits (d+16) := by unfold Fits;omega
  obtain ⟨u,op,stored⟩ := WideOperation.product t fit price 1000000
  have c := FundChunk.wide stored fit
  refine ⟨u,?_,⟨n,?_,?_,c.write.quiet.trans fr.trace⟩,c.level,?_,?_,?_⟩
  · rw [DefaultPending.mark,bind (RouteRule.wordLoad ..)]
    exact op
  · rw [c.level];exact fr.level
  · intro j hj
    exact (c.frame j (by unfold inSpanNat;omega)).trans (fr.keep j hj)
  · exact c.keep h.observed (.inr (by rw [width];omega))
  · exact c.keep h.debt (.inr (by rw [amount,width];omega))
  · rw [DefaultPendingRule.mark,eq]
    exact c.write.data

end Program.DefaultPendingMark
