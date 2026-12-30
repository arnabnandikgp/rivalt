import PlaceExit
import PlaceReceipt

namespace Program.PlaceMovement
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FundBuffer (Source header headerBytes)
open EventBuffer (descriptor)
open CollectSequence (bind)
open MakerInitRule (part)
variable {s : SvmState} {r : Ptr} {record : Bytes}

abbrev tag : Ptr := 0x69ba7d4503072022

def event (record : Bytes) (next : Nat) : Bytes :=
  encode 8 tag.toNat ++ [7] ++ part record 42 32 ++ part record 75 6 ++
    part record 10 32 ++ encode 8 next ++ [0,0]

theorem emit (d : Source s r record) (wide : 124 ≤ record.length)
    (room : 112 ≤ s.stackSp.toNat) (next : Ptr) :
    ∃ u, PlaceExit.movement r next s = .ok () u ∧
      GovernEmit.Emits s u (event record next.toNat) := by
  obtain ⟨t,op,h⟩ := FundBuffer.startHeader s 112 89 tag (by decide) (by decide) room
  obtain ⟨v,o1,a⟩ := h.field d 42 32 (by omega)
  obtain ⟨w,o2,b⟩ := a.field d 75 6 (by omega)
  obtain ⟨z,o3,c⟩ := b.field d 10 32 (by omega)
  let p := s.stackSp-112
  let dst := p+16+79
  let y := z.writeU64 dst next
  have stored : storeU64 (p+16) 79 next z = .ok () y := rfl
  have k := EventBuffer.wide c.frame dst next c.atEnd (by rw [c.length];decide)
  have pad : storeU16 (p+16) 87 0 y = .ok () (y.writeU16 (p+16+87) 0) := rfl
  have bytes := EventBuffer.half k (p+16+87) 0
    (by rw [List.length_append,c.length,width];simp [p,UInt64.add_assoc])
    (by rw [List.length_append,c.length,width];decide)
  have final : EventBuffer.Sized 112 s (y.writeU16 (p+16+87) 0) p
      (descriptor p 89 ++ event record next.toNat) := by
    simp only [headerBytes,event,part,List.append_assoc] at bytes ⊢
    exact bytes
  have size : (event record next.toNat).length = 89 := by
    simp only [event,width,part,List.length_append,List.length_drop,List.length_take,
      List.length_cons,List.length_nil]
    omega
  have logged := EventBuffer.finishAt 89 (by decide) final size
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.trace,final.keeps⟩
  have cut : PlaceExit.movement r next = (do
      let p ← header 112 89 tag
      memcpy (p+16+9) (r+42) 32
      memcpy (p+16+41) (r+75) 6
      memcpy (p+16+47) (r+10) 32
      storeU64 (p+16) 79 next
      storeU16 (p+16) 87 0
      sysLogData p 1) := by
    simp only [PlaceExit.movement,header,tag,GovernRole.assoc,CreateInvoke.pureBind]
  rw [cut,bind op]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  rw [bind stored,bind pad]
  exact logged

end Program.PlaceMovement
