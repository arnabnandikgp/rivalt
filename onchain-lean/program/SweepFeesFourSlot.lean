import SweepFeesWire
import TopUpInsuranceHeader
import BankActiveCounters
import FundSpec

namespace Program.SweepFeesFourSlot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame compose after keyAfter)
open SweepFeesWire (Slots witnesses)
open SweepFeesRule (Bundle environment counter counters)
open AccountView (dataPtr keyPtr ownerPtr)
open OrderRule (Row)
open BankSlot (Slot)
variable {s t u v w : SvmState} {q : Slots} {rt : StartRule.Runtime} {b : Bundle}
    {p pid : Ptr} {r : Row} {n : Nat}

def Pass (s : SvmState) (p pid : Ptr) :=
  s.readU8 p = ABI.nonDupMarker ∧ s.readU8 (p+ABI.accIsWritableOffset) ≠ 0 ∧
  readPubkey s (ownerPtr p) = readPubkey s pid ∧ s.readU8 (p+ABI.accIsExecutableOffset) = 0 ∧
  s.readU64 (p+ABI.accDataLenOffset) = 59 ∧ s.readU64 (dataPtr p) = 0x1e6c9e98d01fc90f

theorem read :
    SweepFees.slot p pid s = .ok () t ↔ Pass s p pid ∧ t = s := by
  simp [Pass,SweepFees.slot,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,requireWritable_ok_iff,
    requireKeyEq_ok_iff,AccountView.isExecutable,AccountView.dataLen,loadU64,rawLoadU64,
    rawLoadU8,require_ok_iff,and_assoc,SvmState.readU8]

theorem slot (im : Slot s p r.raw r.funds) (program : Address.Stored s pid rt.env.program) :
    SweepFees.slot p pid s = .ok () t ↔ counter rt r ∧ t = s := by
  have own := AccountImage.keyEq im.info.program.bytes.data program.bytes.data
  have exc : s.readU8 (p+ABI.accIsExecutableOffset) = 0 ↔ r.raw.executable = false := by
    simpa using not_congr im.executable
  have len : s.readU64 (p+ABI.accDataLenOffset) = 59 ↔ r.raw.data.length = 59 :=
    TopUpInsuranceHeader.size im 59
  have tag (width : r.raw.data.length = 59) : s.readU64 (dataPtr p) = 0x1e6c9e98d01fc90f ↔
      r.raw.data.take 8 = [15,201,31,208,152,158,108,30] :=
    AccountImage.tagEq im.data (by omega) 0x1e6c9e98d01fc90f
  rw [read,Pass,im.writable,own,exc,len]
  constructor
  · rintro ⟨⟨_,wr,owner,off,size,disc⟩,eq⟩
    exact ⟨⟨wr,owner,off,size,(tag size).mp disc⟩,eq⟩
  · rintro ⟨⟨wr,owner,off,size,disc⟩,eq⟩
    exact ⟨⟨im.info.marker,wr,owner,off,size,(tag size).mpr disc⟩,eq⟩

def headers (q : Slots) : SolanaM Unit := do
  SweepFees.slot q.c0 q.pid
  SweepFees.slot q.c1 q.pid
  SweepFees.slot q.c2 q.pid
  SweepFees.slot q.c3 q.pid

theorem parts :
    witnesses q = (do
      headers q
      ActivateCounters.check q.m q.c0 q.c1 q.c2 q.c3 q.pid) := by
  simp only [witnesses,SweepFees.counters,headers,ActivateCounters.check,GovernRole.assoc]

end Program.SweepFeesFourSlot
