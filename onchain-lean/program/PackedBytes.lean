import PackedScan

namespace Program.PackedBytes
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (field)
open PackedRule (offset)
open AccountImage (asByte asKey)
open OwnerRead (wordAt)
variable {s : SvmState} {p : Ptr} {page : Raw}

def atOffset (p : Ptr) (j : Nat) := p + UInt64.ofNat j

theorem add (p : Ptr) (j : Nat) (i : Ptr) :
    atOffset p j + i = p + UInt64.ofNat (j+i.toNat) := by
  rw [atOffset,UInt64.ofNat_add,UInt64.ofNat_toNat,UInt64.add_assoc]

theorem base (p i : Ptr) : p+109+i*390 = atOffset p (offset i.toNat) := by
  rw [atOffset,offset,UInt64.ofNat_add,UInt64.ofNat_mul,UInt64.ofNat_toNat,
    UInt64.add_assoc,UInt64.mul_comm i]
  rfl

theorem tail (p : Ptr) (j : Nat) (n : UInt32) :
    atOffset p j + 201 + n.toUInt64*44 = atOffset p (j+201+n.toNat*44) := by
  have cast : UInt64.ofNat n.toNat = n.toUInt64 := by
    rw [← UInt32.toNat_toUInt64,UInt64.ofNat_toNat]
  simp only [atOffset,UInt64.ofNat_add,UInt64.ofNat_mul,cast,UInt64.add_assoc]
  rfl

variable (im : BytesAt s p page.data)
include im

theorem one (j : Nat) (i : Ptr) (bound : j+i.toNat < page.data.length) :
    s.readU8 (atOffset p j + i) = byte page (j+i.toNat) := by
  rw [add];exact asByte im _ bound

theorem eight (j : Nat) (i : Ptr) (bound : j+i.toNat+8 ≤ page.data.length) :
    s.readU64 (atOffset p j + i) = word page (j+i.toNat) := by
  rw [add];exact wordAt im _ bound

theorem addr (j : Nat) (i : Ptr) (bound : j+i.toNat+32 ≤ page.data.length) :
    AccountImage.KeyAt s (atOffset p j + i) (key page (j+i.toNat)) := by
  rw [add];exact asKey im _ bound

theorem four (j : Nat) (i : Ptr) (bound : j+i.toNat+4 ≤ page.data.length) :
    (s.readU32 (atOffset p j + i)).toNat = read page.data (j+i.toNat) 4 := by
  rw [add];exact read32 im _ bound

theorem disc (j : Nat) (bound : j+8 ≤ page.data.length) :
    s.readU64 (atOffset p j) = 0x68becf5a2b41977d ↔
    field page j 8 = [125,151,65,43,90,207,190,104] := by
  have d := FundChunk.part im j 8 bound
  have eq := AccountImage.tagEq d (by rw [List.length_take,List.length_drop];omega)
    0x68becf5a2b41977d
  rw [List.take_take,Nat.min_self] at eq
  exact eq

end Program.PackedBytes
