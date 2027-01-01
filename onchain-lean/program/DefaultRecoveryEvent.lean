import DefaultRecoverySlices

namespace Program.DefaultRecoveryEvent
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
open FundBuffer (Source headerBytes)
open EventBuffer (descriptor)
open DefaultRecoverySlices (scope account sequencePart revisionPart)
open DefaultRecoveryPlan (admitCase)
open AdlPermitRule (address)

structure Sources (s : SvmState) (q : Slots) (d : Ptr) (b : Bundle) : Prop where
  evidenceData : Source s (dataPtr q.e) b.e.raw.data
  caseKey : Source s (keyPtr q.e) (address b.e)
  guardian : Source s (keyPtr q.g) (address b.g)
  debt : Source s d (amount b)
  risk : Source s (dataPtr q.risk) (updated b.risk.raw)

def emit (q : Slots) (d : Ptr) : SolanaM Unit := do
  let buf ← FundBuffer.header 200 181 0xe3067d552a257027
  let a := buf+16
  memcpy (a+9) (dataPtr q.e+10) 44
  memcpy (a+53) (keyPtr q.e) 32
  memcpy (a+85) (dataPtr q.e+62) 32
  memcpy (a+117) (keyPtr q.g) 32
  memcpy (a+149) d 16
  memcpy (a+165) (dataPtr q.risk+230) 8
  memcpy (a+173) (dataPtr q.risk+214) 8
  sysLogData buf 1

theorem parts (q : Slots) (d : Ptr) :
    DefaultRecovery.event q.g (dataPtr q.risk) q.e d = emit q d := by
  simp only [DefaultRecovery.event,emit,FundBuffer.header,Owner.seed,GovernRole.assoc]
  rfl

theorem posted (h : admitCase rt slot msg b rest) (src : Sources s q d b)
    (room : 200 ≤ s.stackSp.toNat) :
    ∃ t, DefaultRecovery.event q.g (dataPtr q.risk) q.e d s = .ok () t ∧
      GovernEmit.Emits s t (event b) := by
  have w := DefaultRecoveryHeader.width h.2.2.1
  have wide : 198 ≤ b.e.raw.data.length := w.e
  have risk : 243 ≤ b.risk.raw.data.length := w.risk
  obtain ⟨size,up⟩ := DefaultRecoveryPlan.size h
  let p := s.stackSp-200
  obtain ⟨x,op,hdr⟩ := FundBuffer.startHeader s 200 181 0xe3067d552a257027 (by decide) (by decide) room
  obtain ⟨y,o1,c1⟩ := hdr.field src.evidenceData 10 44 (by omega)
  obtain ⟨z,o2,c2⟩ := c1.copy src.caseKey 32 (width ..)
  obtain ⟨u,o3,c3⟩ := c2.field src.evidenceData 62 32 (by omega)
  obtain ⟨v,o4,c4⟩ := c3.copy src.guardian 32 (width ..)
  obtain ⟨r,o5,c5⟩ := c4.copy src.debt 16 (width ..)
  obtain ⟨w',o6,c6⟩ := c5.field src.risk 230 8 (by omega)
  obtain ⟨t,o7,c7⟩ := c6.field src.risk 214 8 (by omega)
  have final : EventBuffer.Sized 200 s t p (descriptor p 181 ++ event b) := by
    have frame := c7.frame
    rw [scope h,account h,sequencePart risk,revisionPart risk] at frame
    simp only [headerBytes,event,List.append_assoc] at frame ⊢
    exact frame
  have done := EventBuffer.finishAt 181 (by decide) final size
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.trace,final.keeps⟩
  rw [parts,emit,bind op]
  refine (bind_ok_iff ..).mpr ⟨(),y,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),z,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),u,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),v,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),r,o5,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),w',o6,?_⟩
  exact (bind_ok_iff ..).mpr ⟨(),t,o7,done⟩

end Program.DefaultRecoveryEvent
