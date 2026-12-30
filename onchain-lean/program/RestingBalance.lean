import IndividualIdentity

namespace Program.RestingBalance
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedBytes (atOffset)
open CollectSequence (bind)
variable {s t : SvmState} {p expected current reserved out : Ptr} {page : Raw} {j : Nat}

/-- Each of the two layouts ends with seven words and a status byte.
The live amount uses remaining risk and fee, irrespective of the initial risk. -/
def held (page : Raw) (j : Nat) :=
  (word page (j+40)).toNat + (word page (j+48)).toNat

def opened (page : Raw) (j : Nat) :=
  byte page (j+56) = 1 ∧ 0 < word page (j+32) ∧
    word page (j+32) ≤ word page (j+16) ∧ word page (j+40) ≤ word page (j+24)

theorem readWord (im : BytesAt s p page.data) (bound : j+57 ≤ page.data.length)
    (i : Ptr) (small : i.toNat ≤ 48) :
    loadU64 (atOffset p j) i s = .ok (word page (j+i.toNat)) s := by
  exact (loadU64_ok_iff ..).mpr ⟨(PackedBytes.eight im j i (by omega)).symm,rfl⟩

theorem status (im : BytesAt s p page.data) (bound : j+57 ≤ page.data.length) :
    loadU8 (atOffset p j) 56 s = .ok (byte page (j+56)) s :=
  (loadU8_ok_iff ..).mpr ⟨(PackedBytes.one im j 56
    (by change j+56 < _;omega)).symm,rfl⟩

theorem decode (im : BytesAt s p page.data) (bound : j+57 ≤ page.data.length) :
    PackedRead.amount (atOffset p j) s = .ok out t ↔
      opened page j ∧ out.toNat = held page j ∧ t = s := by
  rw [PackedRead.amount,bind (readWord im bound 16 (by decide)),
    bind (readWord im bound 24 (by decide)),bind (readWord im bound 32 (by decide)),
    bind (readWord im bound 40 (by decide)),bind (readWord im bound 48 (by decide)),
    bind (status im bound)]
  simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,pure_ok_iff,
    Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,opened,held]
  constructor
  · rintro ⟨_,⟨⟨⟨⟨a,b⟩,c⟩,d⟩,rfl⟩,_,⟨cap,rfl⟩,eq,rfl⟩
    exact ⟨⟨a,b,c,d⟩,(PackedAmount.sum ..).mp ⟨cap,eq⟩,rfl⟩
  · rintro ⟨⟨a,b,c,d⟩,eq,rfl⟩
    obtain ⟨cap,add⟩ := (PackedAmount.sum ..).mpr eq
    exact ⟨_,⟨⟨⟨⟨a,b⟩,c⟩,d⟩,rfl⟩,_,⟨cap,rfl⟩,add,rfl⟩

def Eligible (page : Raw) (j : Nat) (expected current reserved : Ptr) :=
  word page (j+8) = expected ∧ expected.toNat+1 < 2^64 ∧ opened page j ∧
    word page j = current ∧ current ≠ 0 ∧ held page j ≤ reserved.toNat

theorem complete (im : BytesAt s p page.data) (bound : j+57 ≤ page.data.length) :
    PlaceReplace.available (atOffset p j) expected current reserved s = .ok out t ↔
      Eligible page j expected current reserved ∧
        out.toNat + held page j = reserved.toNat ∧ t = s := by
  have gen : loadU64 (atOffset p j) 0 s = .ok (word page j) s := by
    have rd : s.readU64 (atOffset p j) = word page j :=
      OwnerRead.wordAt im _ (by omega)
    rw [loadU64_ok_iff,UInt64.add_zero,rd];exact ⟨rfl,rfl⟩
  have rev : loadU64 (atOffset p j) 8 s = .ok (word page (j+8)) s := by
    have rd : s.readU64 (atOffset p j+8) = word page (j+8) :=
      PackedBytes.eight im _ 8 (by change j+8+8 ≤ _;omega)
    rw [← rd];rfl
  have step (a : Ptr) : a ≠ 0xffffffffffffffff ↔ a.toNat+1 < 2^64 := by
    rw [← PlaceAdvance.can,bne_iff_ne]
  rw [PlaceReplace.available,bind gen,bind rev]
  simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,Bool.and_eq_true,beq_iff_eq,
    bne_iff_ne,step,RestingSlot.change,UInt64.toNat_zero,Nat.add_zero,Eligible]
  constructor
  · rintro ⟨u,⟨eq,hu⟩,old,v,load,z,⟨⟨⟨same,nz⟩,max⟩,hz⟩,le,amount,ht⟩
    subst u
    obtain ⟨valid,n,hv⟩ := (decode im bound).mp load
    rw [n] at le amount
    rw [eq] at max
    exact ⟨⟨eq,max,valid,same,nz,le⟩,amount,ht.trans (hz.trans hv)⟩
  · rintro ⟨⟨eq,max,valid,same,nz,le⟩,amount,ht⟩
    have lim := reserved.toNat_lt
    let old := UInt64.ofNat (held page j)
    have n : old.toNat = held page j := by
      rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    rw [← eq] at max
    exact ⟨s,⟨eq,rfl⟩,old,s,(decode im bound).mpr ⟨valid,n,rfl⟩,
      s,⟨⟨⟨same,nz⟩,max⟩,rfl⟩,by rw [n];exact le,by rw [n];exact amount,ht⟩

end Program.RestingBalance
