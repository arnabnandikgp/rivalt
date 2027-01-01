import AdlPermitTerminal

namespace Program.AdlPermitWrite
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
open AdlPermitTerminal (Read left right finish tail)

structure Sources (s : SvmState) (q : Slots) (b : Bundle) (msg : Bytes) extends Read s q b msg where
  evidence : BytesAt s (keyPtr q.e) (address b.e)
  role : BytesAt s (keyPtr q.role) (address b.role)
  evLow : (keyPtr q.e).toNat+32 ≤ (dataPtr q.dst).toNat
  roleLow : (keyPtr q.role).toNat+32 ≤ (dataPtr q.dst).toNat
  fresh : BytesAt s (dataPtr q.dst) (Creation.zeros 208)

def initial (role e dst : Ptr) (k : UInt8) : SolanaM Unit := do
  Create.init dst 0x234f8202b80cb908 k
  let a := dataPtr dst
  memcpy (a+10) (dataPtr e+10) 32
  memcpy (a+42) (dataPtr e+42) 4
  memcpy (a+46) (keyPtr e) 32
  memcpy (a+78) (keyPtr role) 32

def preamble (b : Bundle) (k : UInt8) :=
  encode 8 0x234f8202b80cb908 ++ [7,k] ++ address b.d ++ mid b ++ address b.e ++ address b.role

theorem first (f : Facts b msg) (im : Sources s q b msg) (k : UInt8) :
    ∃ t, initial q.role q.e q.dst k s = .ok () t ∧
      Chunk s t (dataPtr q.dst) 110 (preamble b k) := by
  have w := f.wide
  have := im.high
  have := q.ix.toNat_lt
  have start := StartWrite.beginRecord s (dataPtr q.dst) 0x234f8202b80cb908 k (by omega)
  obtain ⟨a,o1,c1⟩ := left start im.caseData im.caseEnd (by omega) 10 32 (by omega)
  obtain ⟨z,o2,c2⟩ := left c1 im.caseData im.caseEnd (by omega) 42 4 (by omega)
  obtain ⟨w,o3,c3⟩ := MakerInitSpan.append c2 im.evidence 32 (width ..) (by decide) (by omega) (.inr im.evLow)
  obtain ⟨t,o4,c4⟩ := MakerInitSpan.append c3 im.role 32 (width ..) (by decide) (by omega) (.inr im.roleLow)
  refine ⟨t,?_,?_⟩
  · rw [initial]
    refine (bind_ok_iff ..).mpr ⟨(),(((s.writeU64 (dataPtr q.dst) 0x234f8202b80cb908).writeU8
      (dataPtr q.dst+8) 7).writeU8 (dataPtr q.dst+9) k),?_,?_⟩
    · simp only [Create.init,Bind.bind,SolanaM.bind,storeU64,rawStoreU64,
        storeU8,rawStoreU8,UInt64.add_zero]
    refine (bind_ok_iff ..).mpr ⟨(),a,o1,?_⟩
    refine (bind_ok_iff ..).mpr ⟨(),z,o2,?_⟩
    exact (bind_ok_iff ..).mpr ⟨(),w,o3,o4⟩
  · rw [preamble,← f.domain,← f.market]
    exact c4

theorem parts (q : Slots) (k : UInt8) (flag : Bool) :
    AdlPermit.write q.role q.e q.dst q.ix k flag = (do
      initial q.role q.e q.dst k
      if flag then
        memcpy (dataPtr q.dst+110) (q.ix+88) 33
        AdlPermit.endFields (dataPtr q.dst+143) q.ix (dataPtr q.e)
      else
        storeU8 (dataPtr q.dst) 110 0
        AdlPermit.endFields (dataPtr q.dst+111) q.ix (dataPtr q.e) : SolanaM Unit) := by
  simp only [AdlPermit.write,initial,GovernRole.assoc]

theorem written (f : Facts b msg) (im : Sources s q b msg) (k : UInt8) :
    ∃ t, AdlPermit.write q.role q.e q.dst q.ix k (named msg) s = .ok () t ∧
      Chunk s t (dataPtr q.dst) 208 (permit msg b k) := by
  obtain ⟨a,op,c⟩ := first f im k
  have := im.high
  have := q.ix.toNat_lt
  rw [parts,bind op]
  cases flag : named msg
  · have z := c.join (FundChunk.byte a (dataPtr q.dst+110) 0) rfl (by omega)
    obtain ⟨t,done,image⟩ := finish f im.toRead z (by decide)
    refine ⟨t,?_,?_⟩
    · simp only [Bool.false_eq_true,ite_false]
      exact (bind_ok_iff ..).mpr ⟨(),a.writeU8 (dataPtr q.dst+110) 0,rfl,done⟩
    · simp only [permit,optionBytes,flag,Bool.false_eq_true,ite_false]
      exact StartWrite.vacant (n:=32) im.fresh image (by decide)
  · obtain ⟨_,opt,typed⟩ := right c im.ix im.high 88 33 (f.option flag)
    obtain ⟨t,done,image⟩ := finish f im.toRead typed (by decide)
    refine ⟨t,?_,?_⟩
    · simp only [ite_true]
      exact (bind_ok_iff ..).mpr ⟨(),_,opt,done⟩
    · simp only [permit,optionBytes,flag,ite_true,List.append_nil]
      exact image

end Program.AdlPermitWrite
