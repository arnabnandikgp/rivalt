import CancelArrival
import PlacementDepartureLevel
import CancelMovementRefusal

namespace Program.CancelArrivalEvent
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FundBuffer (Source header headerBytes)
open EventBuffer (descriptor)
open CollectSequence (bind)
open MakerInitRule (part)
open CollectLogLevel (Stable copy)
variable {s t : SvmState} {r m next : Ptr} {record member : Bytes}

def event (record member : Bytes) (next : Nat) : Bytes :=
  encode 8 PlaceMovement.tag.toNat ++ [7] ++ part record 42 32 ++ part record 75 6 ++
    part record 10 32 ++ encode 8 next ++ [0] ++ member

theorem emit (d : Source s r record) (wide : 124 ≤ record.length)
    (src : Source s m member) (len : member.length = 75)
    (room : 184 ≤ s.stackSp.toNat) (next : Ptr) :
    ∃ u, CancelArrival.emit r m next s = .ok () u ∧
      GovernEmit.Emits s u (event record member next.toNat) := by
  obtain ⟨t,op,h⟩ := FundBuffer.startHeader s 184 163 PlaceMovement.tag (by decide) (by decide) room
  obtain ⟨v,o1,a⟩ := h.field d 42 32 (by omega)
  obtain ⟨w,o2,b⟩ := a.field d 75 6 (by omega)
  obtain ⟨z,o3,c⟩ := b.field d 10 32 (by omega)
  let p := s.stackSp-184
  let y := z.writeU64 (p+16+79) next
  let blank := y.writeU8 (p+16+87) 0
  have stored : storeU64 (p+16) 79 next z = .ok () y := rfl
  have pad : storeU8 (p+16) 87 0 y = .ok () blank := rfl
  have k := EventBuffer.wide c.frame (p+16+79) next c.atEnd (by rw [c.length];decide)
  have more : FundBuffer.Prefix 184 s y p _ 87 := ⟨k,by rw [List.length_append,c.length,width]⟩
  have first := EventBuffer.single more.frame (p+16+87) 0 more.atEnd (by rw [more.length];decide)
  have body : FundBuffer.Prefix 184 s blank p _ 88 := ⟨first,by rw [List.length_append,more.length];rfl⟩
  obtain ⟨u,put,pre⟩ := body.copy src 75 len
  have final : EventBuffer.Sized 184 s u p (descriptor p 163 ++ event record member next.toNat) := by
    have bytes := pre.frame
    simp only [headerBytes,event,part,List.append_assoc] at bytes ⊢
    exact bytes
  have size : (event record member next.toNat).length = 163 := by
    simp only [event,width,part,List.length_append,List.length_drop,List.length_take,
      List.length_cons,List.length_nil]
    omega
  have logged := EventBuffer.finishAt 163 (by decide) final size
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.trace,final.keeps⟩
  have cut : CancelArrival.emit r m next = (do
      let p ← header 184 163 PlaceMovement.tag
      memcpy (p+16+9) (r+42) 32
      memcpy (p+16+41) (r+75) 6
      memcpy (p+16+47) (r+10) 32
      storeU64 (p+16) 79 next
      storeU8 (p+16) 87 0
      memcpy (p+16+88) m 75
      sysLogData p 1) := by
    simp only [CancelArrival.emit,header,PlaceMovement.tag,GovernRole.assoc,CreateInvoke.pureBind]
  rw [cut,bind op]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  rw [bind stored,bind pad]
  exact (bind_ok_iff ..).mpr ⟨(),_,put,logged⟩

theorem level (ok : CancelArrival.emit r m next s = .ok () t) :
    t.stackSp = s.stackSp-184 := by
  rw [CancelArrival.emit,bind_ok_iff] at ok
  obtain ⟨b,v,alloc,run⟩ := ok
  cases alloc
  suffices depth : ∀ {f : SolanaM Unit} {v : SvmState}, Stable f →
      f v = .ok () t → t.stackSp = v.stackSp by
    refine depth ?_ run
    iterate 3
      refine CollectLogLevel.bind (by intro _ _ _ h;cases h;rfl) ?_
      intro _
    iterate 3
      refine CollectLogLevel.bind (copy _ _ _) ?_
      intro _
    iterate 2
      refine CollectLogLevel.bind (by intro _ _ _ h;cases h;rfl) ?_
      intro _
    refine CollectLogLevel.bind (copy _ _ _) ?_
    intro _
    intro _ _ _ h
    cases h
    rfl
  exact fun stable pass => stable _ _ _ pass

end Program.CancelArrivalEvent
