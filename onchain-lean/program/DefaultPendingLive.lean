import DefaultPendingValue
import DefaultPendingParents

namespace Program.DefaultPendingLive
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
open DefaultPendingFields (Data Width ptrs raw)
open AdlPermitLive (ptr stamp start Clock readClock)
open CollectSequence (bind)
open GovernInput (Frame below)
variable {slot : UInt64}

abbrev Active (rt : Runtime) (slot : UInt64) (b : Bundle) :=
  byte b.risk.raw 242 = 0 ∧ TradeDecision.outcome b.st.raw b.risk.raw slot.toNat rt.now = none

def live (q : Slots) (clk : Ptr) :=
  DefaultPending.live (dataPtr q.st) (dataPtr q.risk) clk

theorem checked (h : Clock s rt slot) (room : 40 < s.stackSp.toNat)
    (im : Data s q b) (w : Width b) :
    live q (ptr s) (start s) = .ok () t ↔ Active rt slot b ∧ t = stamp s := by
  obtain ⟨call,frame,values⟩ := readClock h room
  have atSlot : (stamp s).readU64 (ptr s) = slot := UInt64.toNat_inj.mp values.slot
  have now : ((stamp s).readU64 (ptr s+32)).toBitVec.toInt = rt.now := values.now
  have data := im.later frame
  have flag : (stamp s).readU8 (dataPtr q.risk+242) = byte b.risk.raw 242 :=
    AccountImage.asByte data.risk.bytes 242 (by have := w.risk;omega)
  rw [live,DefaultPending.live,bind call,
    bind (show Owner.check (0 == (0:Ptr)) (stamp s) = .ok () (stamp s) by rfl),
    bind (RouteRule.byteLoad ..),flag,bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,beq_iff_eq,and_assoc,exists_and_left,exists_eq_left]
  rw [bind (show loadU64 (ptr s) 0 (stamp s) = .ok slot (stamp s) by
      simp only [loadU64,rawLoadU64,UInt64.add_zero,atSlot]),bind (RouteRule.wordLoad ..),
      AdlPermitPrefix.accepted data.st.bytes w.st data.risk.bytes w.risk,now]

theorem bounds {state risk : Raw}
    (h : TradeDecision.outcome state risk slot.toNat rt.now = none) (clock : Clock s rt slot) :
    ActivateBounds.Valid risk := by
  rw [← clock.timeEq] at h
  exact (TradeDecision.valid.mp h).2.2.2.2.2.2.2.2.2

end Program.DefaultPendingLive
