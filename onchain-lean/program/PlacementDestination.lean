import PlacementBooked
import PlaceReceipt
import PlaceMask

namespace Program.PlacementDestination
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceWritten (Sources)
open PackedRule (offset)
open Governance (asBytes)
open FundChunk (Chunk)
variable {s t : SvmState} {p m f x ix id : Ptr} {msg data mask : Bytes}
    {margin financial signer : Key}

def row (p id : Ptr) := p+109+390*(id &&& 15)

def start (id : Ptr) := offset (id.toNat % 16)

def old (data : Bytes) (id : Ptr) := (data.drop (start id)).take 390

theorem index (id : Ptr) : (id &&& 15).toNat = id.toNat % 16 := by
  rw [UInt64.toNat_and]
  exact Nat.and_two_pow_sub_one_eq_mod id.toNat 4

theorem rowAt (p id : Ptr) : row p id = p+UInt64.ofNat (start id) := by
  rw [row,UInt64.mul_comm 390,PackedBytes.base,index]
  rfl

theorem bounded (id : Ptr) : 109 ≤ start id ∧ start id+390 ≤ 6349 := by
  unfold start offset
  omega

theorem rowNat (fit : p.toNat+6349 ≤ 2^64) (id : Ptr) :
    (row p id).toNat = p.toNat+start id := by
  have := bounded id
  rw [rowAt,u64_add_ofNat_toNat_noWrap (by omega)]

theorem previous (size : data.length = 6349) (id : Ptr) :
    (old data id).length = 390 := by
  have := bounded id
  rw [old,List.length_take,List.length_drop,size];omega

/-- Marking the active bit preserves the intended row, three identity
sources and instruction. No row image is supplied by the caller. -/
theorem select (src : Sources s p m f x ix margin financial signer msg)
    (page : FundBuffer.Source s p data) (size : data.length = 6349)
    (afterPage : p.toNat+6349 ≤ ix.toNat) (id : Ptr)
    (changed : Chunk s t (p+107) 2 mask) :
    Sources t (row p id) m f x ix margin financial signer msg ∧
      BytesAt t (row p id) (old data id) ∧ t.stackSp.toNat ≤ (row p id).toNat := by
  have bound := bounded id
  have fit := page.image.fits
  have pos := rowNat (p := p) (by omega) id
  have addr : (p+107).toNat = p.toNat+107 := u64_add_ofNat_toNat_noWrap (k := 107) (by omega)
  have im : FundBuffer.Source s (row p id) (old data id) := by
    rw [rowAt]
    exact page.part (start id) 390 (by omega)
  obtain ⟨ma,rec,actor,instr,a,b,c,_⟩ := src
  refine ⟨⟨changed.keep ma (.inr ?_),changed.keep rec (.inr ?_),changed.keep actor (.inr ?_),
    changed.keep instr (.inl (by omega)),by omega,by omega,by omega,by omega⟩,
    changed.keep im.image (.inl (by omega)),by rw [changed.level];exact im.above⟩
  all_goals rw [asBytes,width];omega

end Program.PlacementDestination
