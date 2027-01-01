import CancelPackedLookup
import CancelLookupLink
import CancelPickResult

namespace Program.CancelPackedLookupHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open IndividualRead (Codec terms)
open PackedBytes (atOffset)
open AccountImage (KeyAt asKey asByte keyEq)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height q m r a out id : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {market ma rec page : Raw} {k : Key} {bump : UInt8}

open CancelLookupLink (Linked)
open CancelPickRule (Selected)

variable {margin financial : Key} {derived : Ptr}

def Location (id : Ptr) := id.toNat / 64 ≠ 0 ∧ id.toNat % 64 < 32
def Tagged (page : Raw) := page.data.take 8 = [110,16,26,69,189,219,27,203]

def Identity (margin financial : Key) (page : Raw) (k : Key) (bump : UInt8) :=
  byte page 8 = 1 ∧ byte page 106 < 2 ∧ key page 10 = margin ∧ key page 42 = financial ∧
    k = page.account.key ∧ bump = byte page 9

theorem locate :
    CancelPackedLookup.locate id s = .ok () t ↔ Location id ∧ t = s := by
  have mask : (id &&& 63).toNat = id.toNat % 64 := by
    rw [UInt64.toNat_and]
    exact Nat.and_two_pow_sub_one_eq_mod id.toNat 6
  rw [CancelPackedLookup.locate,require_ok_iff,Bool.and_eq_true,
    decide_eq_true_eq,decide_eq_true_eq,ge_iff_le,UInt64.le_iff_toNat_le,UInt64.lt_iff_toNat_lt,mask,
    show (64:Ptr).toNat = 64 by rfl,show (32:Ptr).toNat = 32 by rfl,Location]
  exact and_congr (and_congr (by omega) Iff.rfl) Iff.rfl

theorem tag (im : BytesAt s p page.data) (len : page.data.length = 6349) :
    CancelPackedLookup.tag p s = .ok () t ↔ Tagged page ∧ t = s := by
  rw [CancelPackedLookup.tag,bind (RouteRule.wordLoad ..),require_ok_iff,beq_iff_eq,
    UInt64.add_zero,AccountImage.tagEq im (by omega)]
  rfl

theorem identity (im : BytesAt s p page.data) (len : page.data.length = 6349)
    (parent : KeyAt s m margin) (position : KeyAt s r financial)
    (account : KeyAt s a page.account.key) (result : KeyAt s derived k) :
    CancelPackedLookup.identity p m r a derived bump s = .ok () t ↔
      Identity margin financial page k bump ∧ t = s := by
  have mm := keyEq (asKey im 10 (by omega)) parent
  have pp := keyEq (asKey im 42 (by omega)) position
  have addr := keyEq account result
  have ver : s.readU8 (p+8) = byte page 8 := asByte im 8 (by omega)
  have stored : s.readU8 (p+9) = byte page 9 := asByte im 9 (by omega)
  have num : s.readU8 (p+106) = byte page 106 := asByte im 106 (by omega)
  simp only [CancelPackedLookup.identity,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
    loadU8_ok_iff,require_ok_iff,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,Identity]
  constructor
  · rintro ⟨_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨⟨⟨v,b⟩,i⟩,rfl⟩,
      _,⟨a,rfl⟩,_,⟨m1,rfl⟩,p1,same⟩
    exact ⟨⟨ver.symm.trans v,num ▸ i,mm.mp m1,pp.mp p1,(addr.mp a).symm,b.symm.trans stored⟩,same⟩
  · rintro ⟨⟨v,i,m1,p1,a,b⟩,same⟩
    exact ⟨_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,
      _,⟨⟨⟨ver.trans v,stored.trans b.symm⟩,num.symm ▸ i⟩,rfl⟩,_,⟨addr.mpr a.symm,rfl⟩,
      _,⟨mm.mpr m1,rfl⟩,pp.mpr p1,same⟩

end Program.CancelPackedLookupHeader
