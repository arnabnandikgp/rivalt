import AdlPermitNet
import BankWirePair

namespace Program.AdlPermitPrefix
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)

open AdlPermitExposure
open Venue.Release (leg)
variable {s t : SvmState} {p q slot now : Ptr} {st risk ip : Raw} {n : Nat}

/-- Anchor reads just the declared fields of these fixed-prefix records.
Only the source image is narrowed. Account output still uses the full row. -/
def cut (a : Raw) (n : Nat) : Raw := {a with data:=a.data.take n}

theorem length {a : Raw} (h : n ≤ a.data.length) : (cut a n).data.length = n := by
  rw [cut,List.length_take,Nat.min_eq_left h]

theorem bytes {a : Raw} (h : BytesAt s p a.data) (n : Nat) :
    BytesAt s p (cut a n).data := BankWirePair.take h n

theorem readCut {a : Raw} {i w : Nat} (fit : i+w ≤ n) :
    Wire.read (cut a n).data i w = Wire.read a.data i w := by
  simp only [cut,Wire.read,List.drop_take,List.take_take,Nat.min_eq_left (show w ≤ n-i by omega)]

theorem live (st risk : Raw) (slot : Nat) (now : Int) :
    TradeDecision.outcome (cut st 51) (cut risk 243) slot now =
    TradeDecision.outcome st risk slot now := by
  simp (disch:=decide) only [TradeDecision.outcome,TradePolicy.profile,TradePolicy.current,
    BankActivationLimit.bounds,byte,word,RiskWire.signed,readCut]
  rfl

theorem bounds (risk : Raw) : ActivateBounds.Valid (cut risk 243) ↔ ActivateBounds.Valid risk := by
  simp (disch:=decide) only [ActivateBounds.Valid,RiskWire.signed,readCut]

theorem position (ip : Raw) : leg (cut ip 157) = leg ip := by
  simp (disch:=decide) only [leg,RiskWire.signed,readCut]

theorem contribution (ip : Raw) : member (cut ip 157) = member ip := by
  simp (disch:=decide) only [member,position,word,readCut]

theorem amount (ip risk : Raw) : equity (cut ip 157) (cut risk 243) = equity ip risk := by
  simp (disch:=decide) only [equity,row,position,word,RiskWire.signed,readCut]

theorem accepted (state : BytesAt s p st.data) (sl : 51 ≤ st.data.length)
    (im : BytesAt s q risk.data) (sz : 243 ≤ risk.data.length) :
    TradeSnapshot.verify p q slot now s = .ok () t ↔
    TradeDecision.outcome st risk slot.toNat now.toBitVec.toInt = none ∧ t = s := by
  rw [TradeDecision.accepted (bytes state 51) (length sl) (bytes im 243) (length sz),
    ← TradeDecision.valid,live]

end Program.AdlPermitPrefix
