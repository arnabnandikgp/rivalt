import PackedIdentity
import PackedRemaining
import RestingBalance

namespace Program.PackedPrior
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedRule (terms offset claim codec)
open PackedBytes (atOffset)
open CollectSequence (bind)
variable {s t : SvmState} {p r b tail id rev k gen out : Ptr} {page rec listing ip : Raw}

def Matches (page rec listing : Raw) (id rev : Ptr) :=
  let j := (id%16).toNat
  rev = 0 ∨ (word page (terms page j+8) = rev ∧
    key page (offset j+50) = key rec 10 ∧
    Wire.read page.data (offset j+148) 4 = Wire.read listing.data 42 4)

def Prior (page ip : Raw) (id rev gen : Ptr) (left : Nat) :=
  let j := (id%16).toNat
  if rev = 0 then Wire.read ip.data 145 4 < 32 ∧ left = (word ip 137).toNat
  else PackedRemaining.Eligible page j rev gen (word ip 137) ∧
    left + (claim page j).held = (word ip 137).toNat

variable (im : BytesAt s p page.data) (len : page.data.length = 6349)
    (lookup : PackedPick.pick p (id%16) id (rev == 0) s = .ok tail s)
include im len lookup

theorem prior (exec : BytesAt s r rec.data) (rl : rec.data.length = 124)
    (market : BytesAt s b listing.data) (ml : listing.data.length = 83) :
    PageOrderRequest.prior p tail r b id rev s = .ok () t ↔ Matches page rec listing id rev ∧ t = s := by
  simp only [PageOrderRequest.prior,beq_iff_eq,Matches]
  split
  · rename_i yes
    simp only [yes,true_or,true_and,pure_ok_iff]
  · rename_i no
    have hit := lookup
    rw [beq_eq_false_iff_ne.mpr no] at hit
    obtain ⟨loc,ok,eq,_⟩ := (PackedTarget.pick im len).mp hit
    let j := (id%16).toNat
    have idx : j < 16 := loc.2.1
    have room : offset j+390 ≤ page.data.length := by unfold offset;omega
    have present : codec page j ∧ byte page (terms page j+56) ≠ 0 := by
      dsimp only [PackedTarget.Accepted] at ok
      split at ok
      · have := ok.2.2;contradiction
      · have lo : 1 ≤ byte page (terms page j+56) := ok.2.2.1.1
        exact ⟨ok.1,fun z => by rw [z] at lo;contradiction⟩
    have bound : terms page j+57 ≤ page.data.length := by
      have := present.1.2.2.2.2.2
      unfold terms
      omega
    have link := AccountImage.keyEq (PackedBytes.addr im (offset j) 50
      (by change offset j+50+32 ≤ _;omega)) (AccountImage.asKey exec 10 (by omega))
    have which : (s.readU32 (atOffset p (offset j)+148)).toNat =
        Wire.read page.data (offset j+148) 4 :=
      PackedBytes.four im (offset j) 148 (by change offset j+148+4 ≤ _;omega)
    have listed : (s.readU32 (b+42)).toNat = Wire.read listing.data 42 4 := read32 market 42 (by omega)
    have sameMarket : s.readU32 (atOffset p (offset j)+148) = s.readU32 (b+42) ↔
        Wire.read page.data (offset j+148) 4 = Wire.read listing.data 42 4 := by
      rw [← UInt32.toNat_inj,which,listed]
    change tail = atOffset p (terms page j) at eq
    rw [eq,PackedBytes.base,Individual.prior,bind (RestingBalance.readWord im bound 8 (by decide)),
      bind_ok_iff,OwnerContext.one]
    simp only [require_ok_iff,beq_iff_eq,no,false_or]
    constructor
    · rintro ⟨_,⟨same,rfl⟩,op⟩
      rw [bind (RestingBalance.status im bound),ite_eq_right present.2] at op
      simp only [bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,loadU32_ok_iff,
        require_ok_iff,beq_iff_eq] at op
      obtain ⟨_,⟨k1,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,v,h⟩ := op
      exact ⟨⟨same,link.mp k1,sameMarket.mp v⟩,h⟩
    · rintro ⟨⟨same,k1,v⟩,h⟩
      refine ⟨s,⟨same,rfl⟩,?_⟩
      rw [bind (RestingBalance.status im bound),ite_eq_right present.2]
      simp only [bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,loadU32_ok_iff,
        require_ok_iff,beq_iff_eq]
      exact ⟨_,⟨link.mpr k1,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,sameMarket.mpr v,h⟩

theorem remaining (data : BytesAt s k ip.data) (width : ip.data.length = 157) :
    PageOrderRequest.available tail k gen rev s = .ok out t ↔
      Prior page ip id rev gen out.toNat ∧ t = s := by
  have value : loadU64 k 137 s = .ok (word ip 137) s := by
    have eq : s.readU64 (k+137) = word ip 137 := OwnerRead.wordAt data 137 (by omega)
    rw [← eq];rfl
  rw [PageOrderRequest.available,bind value]
  simp only [beq_iff_eq,Prior]
  split
  · have orders : (s.readU32 (k+145)).toNat = Wire.read ip.data 145 4 := read32 data 145 (by omega)
    rw [bind (RouteRule.intLoad ..)]
    simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,pure_ok_iff,decide_eq_true_eq,
      UInt32.lt_iff_toNat_lt,orders,UInt64.toNat_inj,show (32:UInt32).toNat = 32 by rfl]
    constructor
    · rintro ⟨_,⟨cap,rfl⟩,same,h⟩;exact ⟨⟨cap,same⟩,h⟩
    · rintro ⟨⟨cap,same⟩,h⟩;exact ⟨_,⟨cap,rfl⟩,same,h⟩
  · rename_i no
    have hit := lookup
    rw [beq_eq_false_iff_ne.mpr no] at hit
    rw [PackedRemaining.selected im len hit,and_assoc]

end Program.PackedPrior
