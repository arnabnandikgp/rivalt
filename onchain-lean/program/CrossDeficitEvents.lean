import CrossDeficitEventSource

namespace Program.CrossDeficitEvents
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CrossDeficitPlan (Track gate step sequence enc128 signal)
open CrossDeficitEventSource (single identity identityLength Updated)
open FundBuffer (Source headerBytes)
open EventBuffer (descriptor)
open CollectSequence (bind)
variable {s : SvmState} {q p k d r : Ptr} {a : Track}

theorem recorded (exactID : Source s (q+42) (identity b)) (market : Source s k (encode 4 (mid x)))
    (amount : Source s d (encode 16 (debt x))) (risk : Updated s r x.risk.raw)
    (len : 103 ≤ b.s.raw.data.length) (room : 112 ≤ s.stackSp.toNat) :
    ∃ t, CrossDeficitHold.gate q k d r s = .ok () t ∧ GovernEmit.Emits s t (gate b x) := by
  let base := s.stackSp-112
  obtain ⟨_,op,hdr⟩ := FundBuffer.startHeader s 112 95 0x5dffb8505b65ec69 (by decide) (by decide) room
  obtain ⟨u,o1,c1⟩ := hdr.copy exactID 40 (identityLength len)
  obtain ⟨v,o2,c2⟩ := c1.copy market 4 (width ..)
  obtain ⟨w,o3,c3⟩ := single c2 1
  obtain ⟨y,o4,c4⟩ := c3.copy amount 16 (width ..)
  obtain ⟨z,o5,c5⟩ := c4.copy risk.flag 1 rfl
  obtain ⟨m,o6,c6⟩ := c5.copy risk.epoch 8 (width ..)
  obtain ⟨n,o7,c7⟩ := c6.copy risk.policy 8 (width ..)
  obtain ⟨t,o8,c8⟩ := c7.copy risk.sequence 8 (width ..)
  have final : EventBuffer.Sized 112 s t base (descriptor base 95 ++ gate b x) := by
    have out := c8.frame
    simp only [gate,headerBytes,identity,List.append_assoc] at out ⊢
    exact out
  have size : (gate b x).length = 95 := by
    simp [gate,address,asBytes,field,width];omega
  have done := EventBuffer.finishAt 95 (by decide) final size
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.trace,final.keeps⟩
  have head : CrossDeficitHold.gate q k d r = (do
      let buf ← FundBuffer.header 112 95 0x5dffb8505b65ec69
      let a := buf+16
      memcpy (a+9) (q+42) 40
      memcpy (a+49) k 4
      storeU8 a 53 1
      memcpy (a+54) d 16
      memcpy (a+70) (r+213) 1
      memcpy (a+71) (r+222) 8
      memcpy (a+79) (r+214) 8
      memcpy (a+87) (r+230) 8
      sysLogData buf 1 : SolanaM Unit) := by
    simp only [CrossDeficitHold.gate,FundBuffer.header,Owner.seed,GovernRole.assoc]
    rfl
  rw [head,bind op]
  refine (bind_ok_iff ..).mpr ⟨(),u,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),v,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),w,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),y,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),z,o5,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),m,o6,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),n,o7,?_⟩
  exact (bind_ok_iff ..).mpr ⟨(),t,o8,done⟩

theorem advanced (id : Source s (q+42) (identity b)) (counter : Source s (q+90) (encode 8 (step b)))
    (revision : Source s (p+101) (encode 8 (sequence b))) (normal : Source s d (enc128 (surplus b xs)))
    (conservative : Source s r (enc128 (surplus b xs - a.withheld*10000)))
    (len : 103 ≤ b.s.raw.data.length) (room : 120 ≤ s.stackSp.toNat) :
    ∃ t, CrossDeficit.signal q p d r s = .ok () t ∧ GovernEmit.Emits s t (signal b xs a) := by
  let base := s.stackSp-120
  obtain ⟨_,op,hdr⟩ := FundBuffer.startHeader s 120 98 0x8e1fc72560a109d3 (by decide) (by decide) room
  obtain ⟨u,o1,c1⟩ := hdr.copy id 40 (identityLength len)
  obtain ⟨v,o2,c2⟩ := c1.copy counter 8 (width ..)
  obtain ⟨w,o3,c3⟩ := c2.copy revision 8 (width ..)
  obtain ⟨y,o4,c4⟩ := single c3 0
  obtain ⟨z,o5,c5⟩ := c4.copy normal 16 (width ..)
  obtain ⟨t,o6,c6⟩ := c5.copy conservative 16 (width ..)
  have final : EventBuffer.Sized 120 s t base (descriptor base 98 ++ signal b xs a) := by
    have out := c6.frame
    simp only [signal,headerBytes,identity,List.append_assoc] at out ⊢
    exact out
  have size : (signal b xs a).length = 98 := by
    simp [signal,address,asBytes,field,enc128,width];omega
  have done := EventBuffer.finishAt 98 (by decide) final size
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.trace,final.keeps⟩
  have head : CrossDeficit.signal q p d r = (do
      let buf ← FundBuffer.header 120 98 0x8e1fc72560a109d3
      let a := buf+16
      memcpy (a+9) (q+42) 40
      memcpy (a+49) (q+90) 8
      memcpy (a+57) (p+101) 8
      storeU8 a 65 0
      memcpy (a+66) d 16
      memcpy (a+82) r 16
      sysLogData buf 1 : SolanaM Unit) := by
    simp only [CrossDeficit.signal,FundBuffer.header,Owner.seed,GovernRole.assoc]
    rfl
  rw [head,bind op]
  refine (bind_ok_iff ..).mpr ⟨(),u,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),v,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),w,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),y,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),z,o5,?_⟩
  exact (bind_ok_iff ..).mpr ⟨(),t,o6,done⟩

end Program.CrossDeficitEvents
