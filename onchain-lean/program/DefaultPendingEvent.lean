import DefaultPendingSlices

namespace Program.DefaultPendingEvent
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
open FundBuffer (Source headerBytes)
open EventBuffer (descriptor)
open DefaultPendingSlices (scope incidentPart account loss sequencePart)

structure Sources (s : SvmState) (q : Slots) (b : Bundle) (slot : UInt64) (k : UInt8) : Prop where
  evidenceData : Source s (dataPtr q.dst) (evidence slot b k)
  caseKey : Source s (keyPtr q.dst) (address b.dst)
  risk : Source s (dataPtr q.risk) (updated b.risk.raw)

def emit (q : Slots) : SolanaM Unit := do
  let buf ← FundBuffer.header 168 149 0x2bf900fc66c607c2
  let a := buf+16
  let e := dataPtr q.dst
  memcpy (a+9) (e+10) 36
  memcpy (a+45) (keyPtr q.dst) 32
  memcpy (a+77) (e+62) 32
  memcpy (a+109) (e+46) 16
  memcpy (a+125) (dataPtr q.risk+230) 8
  memcpy (a+133) (e+182) 16
  sysLogData buf 1

theorem parts (q : Slots) :
    DefaultPending.event (dataPtr q.risk) q.dst = emit q := by
  simp only [DefaultPending.event,emit,FundBuffer.header,Owner.seed,GovernRole.assoc]
  rfl

theorem posted (h : admitCase rt slot msg b rest k) (src : Sources s q b slot k)
    (room : 168 ≤ s.stackSp.toNat) :
    ∃ t, DefaultPending.event (dataPtr q.risk) q.dst s = .ok () t ∧
      GovernEmit.Emits s t (event b) := by
  have w := DefaultPendingFields.width h.2.2.1
  obtain ⟨len,size,up⟩ := DefaultPendingPlan.size h
  let p := s.stackSp-168
  obtain ⟨x,op,h⟩ := FundBuffer.startHeader s 168 149 0x2bf900fc66c607c2 (by decide) (by decide) room
  obtain ⟨y,o1,c1⟩ := h.field src.evidenceData 10 36 (by omega)
  obtain ⟨z,o2,c2⟩ := c1.copy src.caseKey 32 (width ..)
  obtain ⟨u,o3,c3⟩ := c2.field src.evidenceData 62 32 (by omega)
  obtain ⟨v,o4,c4⟩ := c3.field src.evidenceData 46 16 (by omega)
  obtain ⟨r,o5,c5⟩ := c4.field src.risk 230 8 (by have := w.risk;omega)
  obtain ⟨t,o6,c6⟩ := c5.field src.evidenceData 182 16 (by omega)
  have final : EventBuffer.Sized 168 s t p (descriptor p 149 ++ event b) := by
    have frame := c6.frame
    rw [scope _ _ w,account _ _ w,incidentPart _ _ w,sequencePart w.risk,loss _ _ w] at frame
    simp only [headerBytes,event,List.append_assoc] at frame ⊢
    exact frame
  have done := EventBuffer.finishAt 149 (by decide) final size
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.trace,final.keeps⟩
  rw [parts,emit,bind op]
  refine (bind_ok_iff ..).mpr ⟨(),y,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),z,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),u,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),v,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),r,o5,?_⟩
  exact (bind_ok_iff ..).mpr ⟨(),t,o6,done⟩

end Program.DefaultPendingEvent
