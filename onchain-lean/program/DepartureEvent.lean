import PlacementDeparture
import ReleaseMember
import PlaceReceipt

namespace Program.DepartureEvent
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FundBuffer (Source header headerBytes)
open EventBuffer (descriptor)
open CollectSequence (bind)
open MakerInitRule (part)
variable {s : SvmState} {r m : Ptr} {record member : Bytes}

abbrev tag : Ptr := 0x69ba7d4503072022

def event (record member : Bytes) (next : Nat) : Bytes :=
  encode 8 tag.toNat ++ [7] ++ part record 42 32 ++ part record 75 6 ++
    part record 10 32 ++ encode 8 next ++ member ++ [0]

theorem emit (d : Source s r record) (wide : 124 ≤ record.length)
    (src : Source s m member) (len : member.length = 75)
    (room : 184 ≤ s.stackSp.toNat) (next : Ptr) :
    ∃ u, PlacementDeparture.emit r m next s = .ok () u ∧
      GovernEmit.Emits s u (event record member next.toNat) := by
  obtain ⟨t,op,h⟩ := FundBuffer.startHeader s 184 163 tag (by decide) (by decide) room
  obtain ⟨v,o1,a⟩ := h.field d 42 32 (by omega)
  obtain ⟨w,o2,b⟩ := a.field d 75 6 (by omega)
  obtain ⟨z,o3,c⟩ := b.field d 10 32 (by omega)
  let p := s.stackSp-184
  let dst := p+16+79
  let y := z.writeU64 dst next
  have stored : storeU64 (p+16) 79 next z = .ok () y := rfl
  have k := EventBuffer.wide c.frame dst next c.atEnd (by rw [c.length];decide)
  have more : FundBuffer.Prefix 184 s y p _ 87 := ⟨k,by rw [List.length_append,c.length,width]⟩
  obtain ⟨u,copy,pre⟩ := more.copy src 75 len
  have pad : storeU8 (p+16) 162 0 u = .ok () (u.writeU8 (p+16+162) 0) := rfl
  have bytes := EventBuffer.single pre.frame (p+16+162) 0 pre.atEnd (by rw [pre.length];decide)
  have final : EventBuffer.Sized 184 s (u.writeU8 (p+16+162) 0) p
      (descriptor p 163 ++ event record member next.toNat) := by
    simp only [headerBytes,event,part,List.append_assoc] at bytes ⊢
    exact bytes
  have size : (event record member next.toNat).length = 163 := by
    simp only [event,width,part,List.length_append,List.length_drop,List.length_take,
      List.length_cons,List.length_nil]
    omega
  have logged := EventBuffer.finishAt 163 (by decide) final size
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.trace,final.keeps⟩
  have cut : PlacementDeparture.emit r m next = (do
      let p ← header 184 163 tag
      memcpy (p+16+9) (r+42) 32
      memcpy (p+16+41) (r+75) 6
      memcpy (p+16+47) (r+10) 32
      storeU64 (p+16) 79 next
      memcpy (p+16+87) m 75
      storeU8 (p+16) 162 0
      sysLogData p 1) := by
    simp only [PlacementDeparture.emit,header,tag,GovernRole.assoc,CreateInvoke.pureBind]
  rw [cut,bind op]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  rw [bind stored]
  refine (bind_ok_iff ..).mpr ⟨(),_,copy,?_⟩
  rw [bind pad]
  exact logged

end Program.DepartureEvent
