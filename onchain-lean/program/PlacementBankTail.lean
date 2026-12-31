import PlacementBankStep
import BankWithdrawalTable
import PlacementVisits

namespace Program.PlacementBankTail
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open MakerClock (ptr start stamp)
open PlacementBankInput (slots rows)
open PlacementRoute (headers commit)
variable {s t u : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {b : Bool}
open BankTable (descriptor)
open PlacementBankStep (Ready)
variable {keys : Nat → Key} {used : Nat} {q i id mask : Ptr} {legacy : Key}

def rest (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  BankWithdrawalTable.segment s p xs 10 (xs.length-10)

def count (xs : List SerializedAccSpec) : Ptr := UInt64.ofNat xs.length-10

structure Tail (xs : List SerializedAccSpec) (keys : Nat → Key) : Prop where
  canonical : BankAlias.Canonical xs keys
  original : ∀ j, 10 ≤ j → j < xs.length → (descriptor xs j).isDup = false
  passive : ∀ j, 10 ≤ j → j < xs.length → (descriptor xs j).isExecutable = 0

theorem length : (rest s p xs).length = xs.length-10 := by
  simp [rest,BankWithdrawalTable.segment]

variable (good : Ready s p xs len height e b)
include good in
theorem limit : (rest s p xs).length ≤ 64 := by
  have cap := good.2.1.2.2.2.1
  rw [length]
  omega

variable (tail : Tail xs keys)
include tail good

theorem witness : BankWithdrawalTable.Witness xs := by
  constructor
  · intro j hi
    by_cases low : j < 10
    · exact PlacementRawShape.original good.1.2 j low
    · exact tail.original j (by omega) hi
  · intro j lo hi
    by_cases low : j = 9
    · subst j
      have passive := good.2.2.2.2.1
      change ((descriptor xs 9).isExecutable != 0) = false at passive
      simpa using passive
    · exact tail.passive j (by omega) hi

theorem unique : ((rest s p xs).map (·.account.key)).Nodup :=
  BankWithdrawalTable.nodup (witness good tail) tail.canonical (by have := good.1.1;omega)

variable (h : PlacementRawEntry.Runtime s p xs len e)
include h

omit tail in
theorem size : (count xs).toNat = (rest s p xs).length := by
  have eq := MakerRoute.countEq h.bank.wire
  have low := good.1.1
  rw [count,UInt64.toNat_sub_of_le _ _ (by rw [UInt64.le_iff_toNat_le,eq];exact low),
    eq,length]
  rfl

theorem table (fr : Frame s t used) :
    CollectTable.Table t (accPtr p xs 10) (rest s p xs) :=
  BankWithdrawalTable.table h.bank (witness good tail) fr (by decide) (by have := good.1.1;omega)

end Program.PlacementBankTail
