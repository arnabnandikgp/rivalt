import CancelPick
import PackedTarget

namespace Program.CancelPickRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedBytes (atOffset)
open PackedRule (offset codec terms orderId belongs)
open PackedChoice (Current)
open OrderRule (Active)
open CancelPick (select row)
variable {s t : SvmState} {p id out : Ptr} {page : Raw}

def index (id : Ptr) := (id%16).toNat

/-- The signed ID has a nonzero sequence and a six-bit location below
the 32-slot capacity. The upper location bits select the page. -/
def InPage (page : Raw) (id : Ptr) : Prop :=
  id.toNat / 64 ≠ 0 ∧ id.toNat % 64 < 32 ∧
    id.toNat % 64 / 16 = (byte page 106).toNat

/-- On an authenticated page, presence and identity do not imply
liveness. Terminal records are valid lookups when the mask agrees. -/
structure Selected (page : Raw) (id : Ptr) : Prop where
  location : InPage page id
  format : codec page (index id)
  identity : belongs page (index id)
  current : Current page (index id) ((Active page).testBit (index id))
  same : orderId page (index id) = id

theorem mod (id : Ptr) : index id = id.toNat % 16 := by
  rw [index,UInt64.toNat_mod];rfl

theorem small (id : Ptr) : index id < 16 := by rw [mod];omega

theorem location : PackedTarget.Located page (id%16) id ↔ InPage page id := by
  have h : (id%16).toNat = id.toNat % 16 := mod id
  rw [PackedTarget.Located,h,InPage]
  omega

theorem initialized (im : BytesAt s p page.data) (len : page.data.length = 6349)
    (fmt : codec page (index id)) : word page (offset (index id)) ≠ 0 := by
  have fit : offset (index id) + 8 ≤ page.data.length := by
    have := small id
    unfold offset
    omega
  have tag := (PackedBytes.disc im _ fit).mpr fmt.1
  have eq : s.readU64 (atOffset p (offset (index id))) = word page (offset (index id)) :=
    OwnerRead.wordAt im _ fit
  rw [← eq,tag]
  decide

theorem complete (im : BytesAt s p page.data) (len : page.data.length = 6349) :
    select p id s = .ok out t ↔ Selected page id ∧ out = atOffset p (terms page (index id)) ∧ t = s := by
  rw [select,PackedTarget.pick im len,location]
  constructor
  · rintro ⟨loc,ok,q,same⟩
    unfold PackedTarget.Accepted at ok
    dsimp only at ok
    split at ok
    · cases ok.2.2
    · exact ⟨⟨loc,ok.1,ok.2.1,ok.2.2.1,ok.2.2.2⟩,q,same⟩
  · rintro ⟨ok,q,same⟩
    refine ⟨ok.location,?_,q,same⟩
    change (if word page (offset (index id)) = 0 then _ else _)
    rw [ite_eq_right (initialized im len ok.format)]
    exact ⟨ok.format,ok.identity,ok.current,ok.same⟩

end Program.CancelPickRule
