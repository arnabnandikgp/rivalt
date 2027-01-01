import BackstopExitHeader
import FundBuffer

namespace Program.BackstopExitEvent
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open BackstopExitRule
variable {f : Fixed}
open BackstopExitHeader (Slots slots Images)
open StartInput (Input)
variable {q : Slots}
open FundBuffer (Source header headerBytes)
open EventBuffer (descriptor)
open CollectSequence (bind)
open MakerInitRule (part)
variable {m d k : Ptr} {ma ca addr : Bytes}

theorem logged (src : Source s m ma) (wide : 162 ≤ ma.length)
    (cap : Source s d ca) (fit : 127 ≤ ca.length) (who : Source s k addr)
    (length : addr.length = 32) (room : 240 ≤ s.stackSp.toNat) :
    ∃ u, BackstopExit.emit m d k s = .ok () u ∧
      GovernEmit.Emits s u (event ma ca addr) := by
  obtain ⟨t,op,h⟩ := FundBuffer.startHeader s 240 222 0xc807ccc5e2bb402d
    (by decide) (by decide) room
  obtain ⟨_,o1,a⟩ := h.field src 10 32 (by omega)
  obtain ⟨_,o2,b⟩ := a.field cap 74 4 (by omega)
  obtain ⟨_,o3,c⟩ := b.copy who 32 length
  obtain ⟨_,o4,e⟩ := c.field cap 10 64 (by omega)
  obtain ⟨_,o5,f⟩ := e.field src 42 32 (by omega)
  obtain ⟨_,o6,g⟩ := f.field cap 119 8 (by omega)
  obtain ⟨_,o7,i⟩ := g.field cap 118 1 (by omega)
  obtain ⟨u,o8,pre⟩ := i.field cap 78 40 (by omega)
  let p := s.stackSp-240
  have final : EventBuffer.Sized 240 s u p (descriptor p 222 ++ event ma ca addr) := by
    have bytes := pre.frame
    simp only [headerBytes,event,part,List.append_assoc] at bytes ⊢
    exact bytes
  have size : (event ma ca addr).length = 222 := by
    simp only [event,width,part,List.length_append,List.length_drop,List.length_take,
      List.length_cons,List.length_nil]
    omega
  have done := EventBuffer.finishAt 222 (by decide) final size
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.trace,final.keeps⟩
  have cut : BackstopExit.emit m d k = (do
      let p ← FundBuffer.header 240 222 0xc807ccc5e2bb402d
      memcpy (p+16+9) (m+10) 32
      memcpy (p+16+41) (d+74) 4
      memcpy (p+16+45) k 32
      memcpy (p+16+77) (d+10) 64
      memcpy (p+16+141) (m+42) 32
      memcpy (p+16+173) (d+119) 8
      memcpy (p+16+181) (d+118) 1
      memcpy (p+16+182) (d+78) 40
      sysLogData p 1) := by
    simp only [BackstopExit.emit,FundBuffer.header,GovernRole.assoc,CreateInvoke.pureBind]
  rw [cut,bind op]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o6,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o7,?_⟩
  exact (bind_ok_iff ..).mpr ⟨(),_,o8,done⟩

end Program.BackstopExitEvent
