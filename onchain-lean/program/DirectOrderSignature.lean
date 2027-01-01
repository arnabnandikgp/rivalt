import DirectOrderMenu
import DirectOrderSelector

namespace Program.DirectOrderSignature
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FillIntentRows (Shape count)
open DirectOrder (menu inspect signature)
variable {s t u : SvmState} {p len n tag height q : Ptr} {msg ix : Bytes}

open DirectOrderSelector (Signed)
open DirectOrderMenu (Submitted)

def Input (msg : Bytes) (height tag : Ptr) :=
  Signed msg height tag ∧ Shape (msg.drop 8) ∧ (tag = menu → Submitted (msg.drop 8))

theorem suffix (im : BytesAt s p ix) (size : len.toNat = ix.length) (fmt : Shape ix)
    (num : n.toNat = count ix) :
    (do if tag == menu then inspect p len n
        return tag) s = .ok q t ↔
      (tag = menu → Submitted ix) ∧ q = tag ∧ t = s := by
  by_cases h : tag = menu
  · rw [beq_iff_eq.mpr h,ite_eq_left rfl]
    simp only [bind_ok_iff,OwnerContext.one,DirectOrderMenu.complete im fmt num size,pure_ok_iff,h,
      forall_const]
    constructor
    · rintro ⟨_,⟨yes,rfl⟩,rfl,rfl⟩
      exact ⟨yes,rfl,rfl⟩
    · rintro ⟨yes,rfl,rfl⟩
      exact ⟨_,⟨yes,rfl⟩,rfl,rfl⟩
  · rw [beq_eq_false_iff_ne.mpr h,ite_eq_right (by decide)]
    simp [pure_ok_iff,h]

theorem complete (im : BytesAt s p msg) (size : len.toNat = msg.length) :
    signature p len height s = .ok tag t ↔ Input msg height tag ∧ t = s := by
  have arg (room : 8 ≤ msg.length) :
      (len-8).toNat = (msg.drop 8).length := by
    rw [u64_sub_toNat_noWrap (by rw [size];exact room),size,List.length_drop];rfl
  rw [signature,bind_ok_iff]
  constructor
  · rintro ⟨k,u,first,rest⟩
    obtain ⟨ok,rfl⟩ := (DirectOrderSelector.complete im size).mp first
    have part := RouteAccepted.part im 8 ok.1
    rw [bind_ok_iff] at rest
    obtain ⟨n,v,parse,last⟩ := rest
    obtain ⟨shape,num,rfl⟩ := (FillIntentRows.decoded part (arg ok.1)).mp parse
    obtain ⟨submitted,rfl,rfl⟩ := (suffix (tag:=k) part (arg ok.1) shape num).mp last
    exact ⟨⟨ok,shape,submitted⟩,rfl⟩
  · rintro ⟨⟨ok,shape,submitted⟩,same⟩
    subst t
    refine ⟨tag,s,(DirectOrderSelector.complete im size).mpr ⟨ok,rfl⟩,?_⟩
    have part := RouteAccepted.part im 8 ok.1
    have fit := part.fits
    have hi := shape.1
    have num : (UInt64.ofNat (count (msg.drop 8))).toNat = count (msg.drop 8) := by
      rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    rw [bind_ok_iff]
    exact ⟨_,s,(FillIntentRows.decoded part (arg ok.1)).mpr ⟨shape,num,rfl⟩,
      (suffix part (arg ok.1) shape num).mpr ⟨submitted,rfl,rfl⟩⟩

end Program.DirectOrderSignature
