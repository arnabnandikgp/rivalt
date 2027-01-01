import PackedChoice

namespace Program.PackedUse
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PackedBytes (atOffset)
open PackedRule (offset codec terms orderId belongs)
variable {s t : SvmState} {p i id out : Ptr} {live create : Bool} {page : Raw} {j : Nat}
open PackedChoice (Current Permitted result)

def Used (page : Raw) (j : Nat) (id : Ptr) (live create : Bool) : Prop :=
  codec page j ∧ belongs page j ∧ Current page j live ∧ Permitted page j id create

theorem occupied (im : BytesAt s p page.data) (len : page.data.length = 6349)
    (idx : i.toNat < 16) :
    PackedPick.occupied p (atOffset p (offset i.toNat)) i id live create s = .ok out t ↔
      Used page i.toNat id live create ∧ out = result p page i.toNat create ∧ t = s := by
  simp only [PackedPick.occupied,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨q,u,read,v,identity,chosen⟩
    obtain ⟨format,eq,same⟩ := (PackedFields.fields im len idx).mp read
    subst u q
    obtain ⟨yes,same⟩ := (PackedId.identity im len idx rfl).mp identity
    subst v
    obtain ⟨current,allowed,ok⟩ := (PackedChoice.choose im len idx format).mp chosen
    exact ⟨⟨format,yes,current,allowed⟩,ok⟩
  · rintro ⟨⟨format,yes,current,allowed⟩,ok⟩
    exact ⟨_,_,(PackedFields.fields im len idx).mpr ⟨format,rfl,rfl⟩,
      _,(PackedId.identity im len idx rfl).mpr ⟨yes,rfl⟩,
      (PackedChoice.choose im len idx format).mpr ⟨current,allowed,ok⟩⟩

theorem liveBit (mask : UInt16) (i : Ptr) (idx : i.toNat < 16) :
    (((mask.toUInt64 >>> i) &&& 1) != 0) = mask.toNat.testBit i.toNat := by
  have shift : (mask.toUInt64 >>> i).toNat.testBit 0 = mask.toNat.testBit i.toNat := by
    rw [UInt64.toNat_shiftRight,UInt16.toNat_toUInt64,Nat.mod_eq_of_lt (by omega : i.toNat < 64),
      Nat.testBit_shiftRight,Nat.add_zero]
  rw [← shift,Nat.testBit_zero]
  apply Bool.eq_iff_iff.mpr
  rw [bne_iff_ne,ne_eq,← UInt64.toNat_inj,UInt64.toNat_and,
    show (1:Ptr).toNat = 1 by rfl,UInt64.toNat_zero,Nat.and_one_is_mod,decide_eq_true_eq]
  omega

theorem bound (id i : Ptr) (number : UInt8) :
    (number < 2 && i < 16 && id >= 64 && (id &&& 63) == number.toUInt64*16+i) = true ↔
    number.toNat < 2 ∧ i.toNat < 16 ∧ 64 ≤ id.toNat ∧
      id.toNat % 64 = number.toNat*16+i.toNat := by
  have val : i < 16 ↔ i.toNat < 16 := UInt64.lt_iff_toNat_lt
  have page : number < 2 ↔ number.toNat < 2 := UInt8.lt_iff_toNat_lt
  rw [Bool.and_eq_true,Bool.and_eq_true,Bool.and_eq_true,decide_eq_true_eq,
    decide_eq_true_eq,page,val,and_assoc,and_assoc]
  apply and_congr_right;intro _
  apply and_congr_right;intro size
  rw [← Bool.and_eq_true,PackedId.location _ _ _ size]

end Program.PackedUse
