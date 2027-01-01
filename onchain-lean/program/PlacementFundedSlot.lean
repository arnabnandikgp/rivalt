import PlacementSlotResult
import PlacementCharge

namespace Program.PlacementFundedSlot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementSlotResult (Success store)
open RestingSlot (bit)
open PlacementCharge (quote fee)
variable {s : SvmState} {p aggregate siblings : Ptr} {isolated opening : Bool}
    {msg : Bytes} {pre post : List Portfolio.Row} {x : Portfolio.Row}
    {cash risk next : Int} {restricted : Bool}

def word (n : Int) : Ptr := UInt64.ofNat n.toNat

theorem narrow {n : Int} (lo : 0 ≤ n) (hi : n < 2^64) :
    ((word n).toNat : Int) = n := by
  rw [word,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  omega

theorem diff {a b : Ptr} (le : b.toNat ≤ a.toNat) :
    (a-b).toNat = a.toNat-b.toNat := by
  have := a.toNat_lt
  rw [UInt64.toNat_sub,Nat.mod_eq_sub_mod (by omega),Nat.mod_eq_of_lt (by omega)]
  omega

/-- Siblings includes reservations in other cross markets. The selected
slot includes the old order and may contain other orders on this market.
Only the amount belonging to this order is replaced. -/
theorem applyQuote
    (ok : quote msg cash siblings.toNat pre post x restricted = some (risk,next))
    (fits : p.toNat+96 ≤ 2^64)
    (before : (s.readU64 (p+84)).toNat ≤ aggregate.toNat)
    (covers : aggregate.toNat ≤ (s.readU64 (p+84)).toNat + siblings.toNat)
    (noOther : isolated = true → s.readU64 (p+84) = aggregate)
    (capacity : isolated = true → opening = true → (s.readU32 (p+92)).toNat < 32)
    (room : (s.readU32 (p+92)).toNat + bit opening < 2^32)
    (prior : siblings.toNat ≤ aggregate.toNat) :
    let old := aggregate-siblings
    let total := word next
    let held := total-siblings
    (held.toNat : Int) = risk + fee msg ∧ (total.toNat : Int) = next ∧
    ∃ t, PlacementSlot.change p old held total isolated opening s = .ok () t ∧
      (t.readU64 (p+84)).toNat ≤ total.toNat := by
  obtain ⟨_,_,eq,gt,_,fit⟩ := PlacementCharge.funded ok
  have nat := narrow (n := next) (by omega) fit
  have newHold := diff (a := word next) (b := siblings) (by omega)
  have oldHold := diff prior
  let a := (s.readU64 (p+84)).toNat - (aggregate-siblings).toNat + (word next-siblings).toNat
  let n := (s.readU32 (p+92)).toNat + bit opening
  have amount : (UInt64.ofNat a).toNat = a := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by unfold a;omega)]
  have count : (UInt64.ofNat n).toNat = n := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by unfold n;omega)]
  refine ⟨by omega,nat,?_⟩
  have valid : Success s p (aggregate-siblings) (word next-siblings) (word next)
      isolated opening (UInt64.ofNat a) (UInt64.ofNat n) := by
    refine ⟨capacity,by omega,?_,count,by omega,?_⟩
    · unfold a at amount ⊢;omega
    · intro yes
      apply UInt64.toNat_inj.mp
      rw [amount]
      unfold a
      rw [noOther yes,oldHold,newHold]
      omega
  let u := store s p (UInt64.ofNat a) (UInt64.ofNat n)
  have success := PlacementSlotResult.result.mpr
    ⟨_,_,valid,(rfl : u = store s p (UInt64.ofNat a) (UInt64.ofNat n))⟩
  obtain ⟨sum,_⟩ := PlacementSlotResult.stored fits success
  exact ⟨u,success,by omega⟩

end Program.PlacementFundedSlot
