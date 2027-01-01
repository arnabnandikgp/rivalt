import RankMenu
import FillVolume
import RouteRule

namespace Program.RankVector
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open RankMenu (slot legal)
open PackedBytes (atOffset)
variable {s : SvmState} {p n makers q a b c : Ptr} {msg : Bytes} {i : Nat}

def Good (makers q a b c : Nat) :=
  (2 ≤ makers ∨ b = 0) ∧ (3 ≤ makers ∨ c = 0) ∧ (a = 0 ∨ b = 0 ∨ c = 0) ∧ a+b+c = q

theorem bounded :
    legal makers q a b c = true ↔ Good makers.toNat q.toNat a.toNat b.toNat c.toNat := by
  simp only [legal,Good,Bool.and_eq_true,Bool.or_eq_true,decide_eq_true_eq,
    ge_iff_le,UInt64.le_iff_toNat_le,beq_iff_eq,← UInt64.toNat_inj,UInt64.toNat_zero,
    FillVolume.fits,and_assoc,or_assoc]
  have eq (le : a.toNat+b.toNat+c.toNat ≤ q.toNat) :
      (a+b+c).toNat = a.toNat+b.toNat+c.toNat :=
    FillVolume.sum (Nat.lt_of_le_of_lt le q.toNat_lt)
  constructor
  · rintro ⟨one,two,mask,le,amount⟩
    exact ⟨one,two,mask,(eq le).symm.trans amount⟩
  · rintro ⟨one,two,mask,amount⟩
    exact ⟨one,two,mask,by omega,(eq (by omega)).trans amount⟩

def triple (msg : Bytes) (i : Nat) :=
  (Wire.read msg (i*24) 8,Wire.read msg (i*24+8) 8,Wire.read msg (i*24+16) 8)

def value (a b c : Ptr) := (a.toNat,b.toNat,c.toNat)

theorem fields (im : BytesAt s p msg) (wide : (n.toNat+1)*24 ≤ msg.length) :
    let r := slot p n
    value (s.readU64 (r+0)) (s.readU64 (r+8)) (s.readU64 (r+16)) = triple msg n.toNat := by
  have loc : slot p n = atOffset p (n.toNat*24) := by
    rw [slot,atOffset,UInt64.ofNat_mul,UInt64.ofNat_toNat];rfl
  dsimp only
  rw [loc,value,triple,UInt64.add_zero,PackedBytes.add,PackedBytes.add]
  exact Prod.ext (read64 im _ (by omega)) (Prod.ext
    (read64 im (n.toNat*24+8) (by omega)) (read64 im (n.toNat*24+16) (by omega)))

theorem decrease (nz : n ≠ 0) : (n-1).toNat+1 = n.toNat := by
  have h : n.toNat ≠ 0 := by simpa [← UInt64.toNat_inj] using nz
  rw [u64_sub_toNat_noWrap (by change 1 ≤ n.toNat;omega)]
  change n.toNat-1+1 = _
  omega

end Program.RankVector
