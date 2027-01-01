import AdlPermitWrite

namespace Program.AdlPermitEvent
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open AdlPermitFields (Data Width)
open AdlPermitPlan (admitCase)
open FundChunk (Chunk)
open CollectSequence (bind)
variable {slot : UInt64} {k : UInt8} {d : Ptr}
open AdlPermitBytes (Facts)
open AdlPermitEligibility (value)
open FundBuffer (Prefix Source headerBytes)
open EventBuffer (descriptor)

structure Sources (s : SvmState) (q : Slots) (d : Ptr) (b : Bundle) (msg : Bytes) : Prop where
  evidence : Source s (dataPtr q.e) b.e.raw.data
  caseKey : Source s (keyPtr q.e) (address b.e)
  permit : Source s (keyPtr q.dst) (address b.dst)
  actor : Source s (keyPtr q.g) (address b.g)
  request : Source s q.ix msg
  deficit : Source s d (value b)

def emit (q : Slots) (d len : Ptr) (n : Nat) : SolanaM Unit := do
  let buf ← FundBuffer.header 288 len 0x1a167af73e64a262
  let a := buf+16
  memcpy (a+9) (dataPtr q.e+10) 44
  memcpy (a+53) (keyPtr q.e) 32
  memcpy (a+85) (keyPtr q.dst) 32
  memcpy (a+117) (keyPtr q.g) 32
  memcpy (a+149) (q.ix+16) (UInt64.ofNat n)
  memcpy (a+UInt64.ofNat (149+n)) d 16
  sysLogData buf 1

theorem parts (q : Slots) (d : Ptr) (flag : Bool) :
    AdlPermit.event q.g q.e q.dst q.ix d flag =
      emit q d (if flag then 270 else 238) (if flag then 105 else 73) := by
  cases flag <;> simp only [AdlPermit.event,emit,FundBuffer.header,Owner.seed,GovernRole.assoc,
    Bool.false_eq_true,ite_false,ite_true] <;> rfl

theorem emitted (f : Facts b msg) (src : Sources s q d b msg) (room : 288 ≤ s.stackSp.toNat)
    (n : Nat) (choice : n = if named msg then 105 else 73)
    (size : (event msg b).length = len.toNat) :
    ∃ t, emit q d len n s = .ok () t ∧ GovernEmit.Emits s t (event msg b) := by
  have fit : 16+n ≤ msg.length ∧ n ≤ 105 ∧ 0 < n := by
    cases yes : named msg
    · rw [yes] at choice
      have := f.len
      simp at choice
      omega
    · rw [yes] at choice
      have := f.option yes
      simp at choice
      omega
  let p := s.stackSp-288
  obtain ⟨x,op,h⟩ := FundBuffer.startHeader s 288 len 0x1a167af73e64a262 (by decide) (by decide) room
  obtain ⟨y,o1,c1⟩ := h.field src.evidence 10 44 (by have := f.wide;omega)
  obtain ⟨z,o2,c2⟩ := c1.copy src.caseKey 32 (width ..)
  obtain ⟨u,o3,c3⟩ := c2.copy src.permit 32 (width ..)
  obtain ⟨v,o4,c4⟩ := c3.copy src.actor 32 (width ..)
  obtain ⟨w,o5,c5⟩ := c4.field src.request 16 n fit.1
    (by change 16+149+n ≤ 288;omega) fit.2.2
  obtain ⟨t,o6,c6⟩ := c5.copy src.deficit 16 (width ..) (by change 16+(149+n)+16 ≤ 288;omega)
  have final : EventBuffer.Sized 288 s t p (descriptor p len ++ event msg b) := by
    have frame := c6.frame
    have part : (msg.drop 16).take n = (msg.drop 16).take 72 ++ optionBytes msg := by
      rw [choice,AdlPermitBytes.message f]
    rw [part,AdlPermitBytes.caseSlice f] at frame
    simp only [headerBytes,event,List.append_assoc] at frame ⊢
    exact frame
  have done := EventBuffer.finishAt len (by decide) final size
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.trace,final.keeps⟩
  rw [emit,bind op]
  refine (bind_ok_iff ..).mpr ⟨(),y,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),z,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),u,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),v,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),w,o5,?_⟩
  exact (bind_ok_iff ..).mpr ⟨(),t,o6,done⟩

theorem posted (h : admitCase rt slot msg b rest k) (src : Sources s q d b msg)
    (room : 288 ≤ s.stackSp.toNat) :
    ∃ t, AdlPermit.event q.g q.e q.dst q.ix d (named msg) s = .ok () t ∧
      GovernEmit.Emits s t (event msg b) := by
  rw [parts]
  refine emitted (AdlPermitBytes.facts h) src room _ rfl ?_
  rw [(AdlPermitPlan.size h).2]
  cases named msg <;> rfl

end Program.AdlPermitEvent
