import TopUpInsuranceCredit
import FundBuffer

namespace Program.TopUpInsuranceEvent
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open TopUpInsuranceRule
variable {s t u z post : SvmState} {p len n pid : Ptr} {xs : List SerializedAccSpec}
    {rt : StartRule.Runtime} {b : Bundle} {rest input out : List Row} {msg : Bytes}
open TopUpInsuranceWire (Slots slots resolve)
open BankSlot (Slot)
variable {q : Slots} {r : Row}
open FundBuffer (Prefix Source headerBytes)
open EventBuffer (descriptor)
open CollectSequence (bind)

def beginEvent : SolanaM Ptr := do
  let p ← FundBuffer.header 128 109 0xce21388a5017489e
  storeU64 (p+16) 9 (← getClockSlot)
  return p

theorem began (layout : EventBuffer.Layout s) :
    let p := s.stackSp-128
    ∃ t, beginEvent s = .ok p t ∧
      Prefix 128 s t p (headerBytes p 109 0xce21388a5017489e ++ encode 8 s.slot.toNat) 17 := by
  let p := s.stackSp-128
  let e := p+16
  have room := layout.room
  have lev : p.toNat+128 = s.stackSp.toNat := by
    unfold p
    rw [u64_sub_toNat_noWrap (by change 128 ≤ _;omega),show (128:Ptr).toNat = 128 by rfl]
    omega
  have b0 := EventBuffer.startAt 128 s p (by omega)
  have b1 := EventBuffer.wide b0 p e (by simp) (by decide)
  have b2 := EventBuffer.wide b1 (p+8) 109 (by simp [width]) (by simp [width])
  have b3 := EventBuffer.wide b2 e 0xce21388a5017489e (by simp [width,e]) (by simp [width])
  have b4 := EventBuffer.single b3 (e+8) 7 (by simp [width,e,UInt64.add_assoc]) (by simp [width])
  obtain ⟨clk,b5⟩ := EventBuffer.clockAt (cap:=128) (by omega) layout.below layout.aligned
    (by decide) (by decide) b4 lev (by simp [width])
  have b6 := EventBuffer.wide b5 (e+9) s.slot (by simp [width,e,UInt64.add_assoc]) (by simp [width])
  let h := ((({s with stackSp := p}.writeU64 p e).writeU64 (p+8) 109).writeU64 e
    0xce21388a5017489e).writeU8 (e+8) 7
  let post := (OwnerClock.stamp h).writeU64 (e+9) s.slot
  refine ⟨post,?_,?_,by simp [headerBytes,descriptor,width]⟩
  · change getClockSlot h = .ok s.slot (OwnerClock.stamp h) at clk
    unfold h e at clk
    have alloc : stackAlloc 128 s = .ok p {s with stackSp := p} := rfl
    simp only [beginEvent,alloc,FundBuffer.header,Owner.seed,Bind.bind,SolanaM.bind,Pure.pure,SolanaM.pure,
      storeU64,rawStoreU64,storeU8,rawStoreU8,UInt64.add_zero,UInt64.zero_add,clk]
    rfl
  · simp only [headerBytes,descriptor,List.nil_append,List.append_assoc] at b6 ⊢
    exact b6

structure Sources (s : SvmState) (q : Slots) (b : Bundle) (n : Ptr) : Prop where
  funder : Source s (keyPtr q.g) (asBytes b.g.raw.account.key)
  market : Source s (dataPtr q.market) b.market.raw.data
  vault : Source s (keyPtr q.vault) (asBytes b.vault.raw.account.key)
  ins : Source s (dataPtr q.ins+76) (TopUpInsuranceCredit.bytes b n)

theorem branches (q : Slots) (n : Ptr) :
    TopUpInsurance.event q.g q.market q.ins q.vault n = (do
      let p ← beginEvent
      (do storeU32 (p+16) 17 (← loadU32 (dataPtr q.market) 42) : SolanaM Unit)
      memcpy (p+16+21) (keyPtr q.g) 32
      memcpy (p+16+53) (keyPtr q.vault) 32
      storeU64 (p+16) 85 n
      (do storeU64 (p+16) 93 (← loadU64 (dataPtr q.ins+76) 0) : SolanaM Unit)
      (do storeU64 (p+16) 101 (← loadU64 (dataPtr q.ins+76) 8) : SolanaM Unit)
      sysLogData p 1) := by
  simp only [TopUpInsurance.event,beginEvent,FundBuffer.header,Owner.seed,GovernRole.assoc,
    CreateInvoke.pureBind,loadU64,UInt64.add_assoc,UInt64.reduceAdd]

theorem logged (src : Sources s q b n) (wide : 83 ≤ b.market.raw.data.length)
    (layout : EventBuffer.Layout s) :
    ∃ t, TopUpInsurance.event q.g q.market q.ins q.vault n s = .ok () t ∧
      GovernEmit.Emits s t (event s.slot b n) := by
  let p := s.stackSp-128
  obtain ⟨t,op,h⟩ := began layout
  obtain ⟨_,o1,a⟩ := h.small src.market 42 (by omega)
  obtain ⟨_,o2,c⟩ := a.copy src.funder 32 (width ..)
  obtain ⟨u,o3,d⟩ := c.copy src.vault 32 (width ..)
  have e : Prefix 128 s (u.writeU64 (p+16+85) n) p _ 93 :=
    ⟨EventBuffer.wide d.frame _ n d.atEnd (by rw [d.length];decide),
     by rw [List.length_append,d.length,width]⟩
  have len : (TopUpInsuranceCredit.bytes b n).length = 16 := by simp [TopUpInsuranceCredit.bytes,width]
  obtain ⟨_,o4,f⟩ := e.word src.ins 0 (by omega)
  obtain ⟨w,o5,g⟩ := f.word src.ins 8 (by omega)
  have split : ((TopUpInsuranceCredit.bytes b n).drop 0).take 8 ++
      ((TopUpInsuranceCredit.bytes b n).drop 8).take 8 = TopUpInsuranceCredit.bytes b n := by
    rw [List.drop_zero,List.take_of_length_le (show ((TopUpInsuranceCredit.bytes b n).drop 8).length ≤ 8
      by rw [List.length_drop,len];decide),List.take_append_drop]
  have final : EventBuffer.Sized 128 s w p (descriptor p 109 ++ event s.slot b n) := by
    have frame := g.frame
    simp only [headerBytes,List.append_assoc,split] at frame
    unfold TopUpInsuranceCredit.bytes at frame
    simp only [event,mid,field,List.append_assoc]
    exact frame
  have size : (event s.slot b n).length = 109 := by
    simp only [event,mid,field,asBytes,width,List.length_append,List.length_drop,List.length_take,
      List.length_cons,List.length_nil]
    omega
  have done := EventBuffer.finishAt 109 (by decide) final size
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.trace,final.keeps⟩
  rw [branches,bind op]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),u.writeU64 (p+16+85) n,rfl,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
  exact (bind_ok_iff ..).mpr ⟨(),_,o5,done⟩

end Program.TopUpInsuranceEvent
