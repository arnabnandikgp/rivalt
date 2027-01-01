import PlacementBankTail

namespace Program.PlacementBankWitness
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
open PlacementBankTail
open AccountView (dataPtr)
open CollectMask (Tracked)

variable (good : Ready s p xs len height e true) (tail : Tail xs keys)
    (h : PlacementRawEntry.Runtime s p xs len e) (fr : Frame s t used)
include good tail h fr

theorem creation (target : AccountImage.KeyAt t q legacy) :
    PackedWitness.creation (dataPtr (accPtr p xs 7)) id (accPtr p xs 10) (count xs)
        q (OwnerPair.program p xs len) 0 t = .ok mask u ↔
      LegacyUse.Epoch (rows s p xs).ma id ∧
      LegacyUse.Absent (rest s p xs) legacy e.runtime.clearing ∧
      Tracked mask (rest s p xs) [legacy] ∧ u = t := by
  have v := PlacementBankInput.images (PlacementRawEntry.input h good.1)
  have legacyInput : LegacyUse.Inputs t (accPtr p xs 10) (count xs) q (OwnerPair.program p xs len)
      0 (rest s p xs) legacy e.runtime.clearing [] :=
    ⟨table good tail h fr,size good h,target,(keyAfter v.program fr).bytes.data,
      limit good,unique good tail,CollectTracked.empty _⟩
  exact LegacyUse.creation legacyInput (after v.ma fr).bytes v.maSize

def index (p len : Ptr) (xs : List SerializedAccSpec) :=
  PlacementExtras.index (accPtr p xs 10) (count xs) (dataPtr (accPtr p xs 8)+10)
    (OwnerPair.program p xs len)

theorem lookup :
    match RiskWire.lookup (rest s p xs) (key (rows s p xs).exec 10) with
    | none => index p len xs t = .err 6023 t
    | some row => ∃ j : Ptr, j.toNat < xs.length-10 ∧ (rest s p xs)[j.toNat]? = some row ∧
        ∃ addr, Input.skipAccounts (accPtr p xs 10) j t = .ok addr t ∧
          Image (CollectTable.input t) addr row ∧
          ∀ k u, index p len xs t = .ok k u ↔
            PlacementTable.Header row e.runtime.clearing ∧ k = j ∧ u = t := by
  have v := PlacementBankInput.images (PlacementRawEntry.input h good.1)
  have target := AccountImage.asKey (after v.exec fr).bytes 10 (by rw [v.execSize];decide)
  have result := PlacementTable.result (table good tail h fr) (size good h) target
    (keyAfter v.program fr).bytes.data
  rw [length] at result
  exact result

theorem consumed {before : Ptr} {prior : List Key} (seen : Tracked before (rest s p xs) prior) :
    PlacementExtras.consume (accPtr p xs 10) (count xs) (dataPtr (accPtr p xs 8))
        (OwnerPair.program p xs len) before t = .ok mask u ↔
      PlacementVisits.Loaded (rest s p xs) (rows s p xs).exec e.runtime.clearing ∧
      Tracked mask (rest s p xs) (key (rows s p xs).exec 10 :: prior) ∧ u = t := by
  have v := PlacementBankInput.images (PlacementRawEntry.input h good.1)
  exact PlacementVisits.consume (table good tail h fr) (size good h) (limit good)
    (unique good tail) seen (after v.exec fr).bytes v.execSize (keyAfter v.program fr).bytes.data

end Program.PlacementBankWitness
