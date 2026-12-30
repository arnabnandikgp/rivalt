import LaneCashServices
import TickMemberRoute

namespace Program.LaneCashDeposit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (field)
open LaneCashWire (Accounts money)
open LaneCashPlan (topUp)
open LaneCashOutcome (position)
open LaneCashProvisional (Shape)
open LaneCashMove (Funds deposit)
open LaneCashHealth (funded)
open LaneEndCredit (limit)
open LaneEndWire (set)
open LaneEndField (len same)
open LaneCashClaimBody (values)
variable {n : Ptr} {a : Accounts} {f : Funds}

def credit (a : Accounts) (n : Ptr) : Funds :=
  ⟨(money a).free-n.toNat,(money a).cash+n.toNat,(money a).fraction⟩

def valid (a : Accounts) (n : Ptr) :=
  0 < n.toNat ∧ n.toNat ≤ (money a).free ∧ (money a).free ≤ limit ∧ (credit a n).cash ≤ limit

def positionAfter (a : Accounts) (n : Ptr) := set a.position 45 8 (credit a n).cash

theorem model :
    deposit (money a) n.toNat = some f ↔ valid a n ∧
      funded (credit a n).cash (money a).fraction ∧ f = credit a n := by
  rw [LaneCashMove.incoming]
  constructor
  · rintro ⟨pos,le,cap,ok,eq⟩
    exact ⟨⟨pos,le,cap,((LaneCashHealth.funded_iff ..).mp ok).1⟩,ok,eq⟩
  · rintro ⟨⟨pos,le,cap,_⟩,ok,eq⟩
    exact ⟨pos,le,cap,ok,eq⟩

theorem sameBytes (xs ys : Bytes) (i : Nat) (slice : (xs.drop i).take ys.length = ys) :
    put xs i ys = xs := by
  rw [put,← List.drop_drop,List.append_assoc]
  exact (congrArg (xs.take i ++ ·) (by
    conv => lhs;lhs;rw [← slice]
    exact List.take_append_drop _ _)).trans (List.take_append_drop _ _)

theorem unchanged (h : Shape a) (n : Ptr) (i k : Nat) (lo : 53 ≤ i) :
    read (positionAfter a n).data i k = read a.position.data i k :=
  same (by rw [h.position];decide) (.inr lo)

theorem size (h : Shape a) (n : Ptr) : (positionAfter a n).data.length = 157 :=
  (len (by rw [h.position];decide)).trans h.position

theorem claims (h : Shape a) (n : Ptr) :
    field (positionAfter a n) 81 48 = values (topUp a (credit a n)) := by
  let p := positionAfter a n
  have sz : p.data.length = 157 := size h n
  have signed (i : Nat) (lo : 81 ≤ i) (hi : i ≤ 113) :
      RiskWire.signed p.data i 16 = RiskWire.signed a.position.data i 16 := by
    rw [RiskWire.signed,RiskWire.signed,unchanged h n i 16 (by omega)]
  have front := CollectLogFields.pair p.data 81 16 16 (by omega)
  have back := CollectLogFields.signed p.data (81+(16+16)) 16 (by omega)
  rw [signed 81 (by decide) (by decide),signed (81+16) (by decide) (by decide)] at front
  rw [signed _ (by decide) (by decide)] at back
  rw [← List.drop_drop] at back
  change (p.data.drop 81).take ((16+16)+16) = _
  rw [List.take_add,front,back]
  rfl

theorem exactPosition (h : Shape a) (n : Ptr) :
    (position a (topUp a (credit a n))).data = (positionAfter a n).data := by
  let p := positionAfter a n
  change put (put p.data 81 (values (topUp a (credit a n)))) 149
      (encode 8 (money a).fraction) = p.data
  rw [sameBytes _ _ 81 (by simp only [values,Cross.enc,List.length_append,width]
                           exact claims h n)]
  apply sameBytes
  rw [width,LaneEndEventWord.slice _ _ _ (by rw [size h];decide),unchanged h n 149 8 (by decide)]
  rfl

end Program.LaneCashDeposit
