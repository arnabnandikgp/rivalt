import RestingCreation

namespace Program.RestingBook
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRights (Claim reserved)
open RestingCalc (move count)
open RestingSlot (bit)
variable {s t : SvmState} {before old held code amount : UInt64} {num : UInt32}
    {pre post : List Claim} {prior next : Option Claim}

/-- Split only at the selected row. This permits equal amounts and
zero holds anywhere in the surrounding book. -/
def book (pre : List Claim) (row : Option Claim) (post : List Claim) :=
  pre ++ row.toList ++ post

def value (row : Option Claim) := reserved row.toList

def added (prior next : Option Claim) := prior.isNone && next.isSome
def removed (prior next : Option Claim) := prior.isSome && next.isNone

theorem sum (pre post : List Claim) (row : Option Claim) :
    reserved (book pre row post) = reserved pre + value row + reserved post := by
  simp only [reserved,book,value,List.map_append,List.sum_append]

theorem countEq (pre post : List Claim) (prior next : Option Claim) :
    (book pre prior post).length + bit (added prior next) =
    (book pre next post).length + bit (removed prior next) := by
  cases prior <;> cases next <;> simp [book,bit,added,removed] <;> omega

theorem closeFits (pre post : List Claim) (prior next : Option Claim) :
    bit (removed prior next) ≤ (book pre prior post).length := by
  cases prior <;> cases next <;> simp [book,bit,removed] <;> omega

theorem amountExact (aggr : before.toNat = reserved (book pre prior post))
    (prev : old.toNat = value prior) (new : held.toNat = value next) :
    move before old held code s = .ok amount t ↔
      amount.toNat = reserved (book pre next post) ∧ t = s := by
  rw [RestingSlot.change,aggr,prev,new,sum,sum]
  constructor
  · rintro ⟨_,eq,rfl⟩
    exact ⟨by omega,rfl⟩
  · rintro ⟨eq,rfl⟩
    exact ⟨by omega,by omega,rfl⟩

theorem countExact (entries : num.toNat = (book pre prior post).length) :
    count num (added prior next) (removed prior next) s = .ok amount t ↔
      amount.toNat = (book pre next post).length ∧ t = s ∧ (book pre next post).length < 2^32 := by
  rw [RestingSlot.adjusted,entries,countEq,and_iff_right (closeFits pre post prior next)]
  constructor
  · rintro ⟨eq,fit,rfl⟩
    exact ⟨by omega,rfl,by omega⟩
  · rintro ⟨eq,rfl,fit⟩
    exact ⟨by omega,by omega,rfl⟩

theorem siblings (aggr : before.toNat = reserved (book pre prior post))
    (prev : old.toNat = value prior) (new : held.toNat = value next)
    (op : move before old held code s = .ok amount t) :
    amount.toNat - value next = reserved (pre ++ post) ∧
    amount.toNat - value next = before.toNat - value prior := by
  have hit := ((amountExact aggr prev new).mp op).1
  rw [sum] at hit aggr
  have extra : reserved (pre ++ post) = reserved pre + reserved post := by
    rw [reserved,List.map_append,List.sum_append];rfl
  omega

end Program.RestingBook
