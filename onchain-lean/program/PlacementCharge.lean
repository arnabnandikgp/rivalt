import PlacementFunding

namespace Program.PlacementCharge
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Portfolio (Row quantum unit)
open PlacementPreview (proposed reserve)
open PlacementFunding (Required increase)
open RestingAdmission (cap)
variable {msg : Bytes} {pre post : List Row} {x : Row}
    {cash held risk next : Int} {restricted : Bool}

def lots (msg : Bytes) : Int :=
  let n : Int := Wire.read msg 68 8
  if PlaceShape.bit msg 67 = 1 then n else -n

def limit (msg : Bytes) : Int := (Wire.read msg 11 8 : Int) * quantum

def fee (msg : Bytes) : Int := Wire.read msg 84 8

def reduce (msg : Bytes) : Bool := PlaceShape.bit msg 10 == 1

/-- The local-unified clearing trader passes zero funded fraction and
zero extra risk reservation. The caller supplies the complete portfolio
split at the selected market and the remaining sibling balance. -/
def quote (msg : Bytes) (cash held : Int) (pre post : List Row) (x : Row)
    (restricted : Bool) : Option (Int × Int) := do
  if Wire.read msg 63 4 ≠ x.market.toNat then none else
    let total ← reserve cash 0 held pre post x (lots msg) (limit msg) (fee msg)
      (Wire.read msg 108 8) restricted (reduce msg)
    return (total-held-fee msg,total)

def Accepted (msg : Bytes) (cash held : Int) (pre post : List Row) (x : Row)
    (restricted : Bool) (risk next : Int) :=
  Wire.read msg 63 4 = x.market.toNat ∧
    Required cash 0 held pre post x (lots msg) (limit msg) (fee msg) (Wire.read msg 108 8)
      restricted (reduce msg) next ∧
    risk = increase (cash*unit) held (pre ++ x::post)
      (pre ++ proposed x (lots msg) (limit msg)::post)

theorem exactQuote :
    quote msg cash held pre post x restricted = some (risk,next) ↔
      Accepted msg cash held pre post x restricted risk next := by
  unfold quote
  by_cases market : Wire.read msg 63 4 = x.market.toNat
  · rw [ite_eq_right (fun h => h market)]
    cases h : reserve cash 0 held pre post x (lots msg) (limit msg) (fee msg)
        (Wire.read msg 108 8) restricted (reduce msg) with
    | none =>
      have no := mt (PlacementFunding.decision (next := next)).mpr (by rw [h];simp)
      simp [Accepted,no]
    | some n =>
      have exact := (PlacementFunding.bounded h).2.2.2.2.2
      rw [Int.add_zero] at exact
      simp [Accepted,market,← PlacementFunding.decision,h,exact,eq_comm,and_comm]
  · simp [market,Accepted]

theorem funded (ok : quote msg cash held pre post x restricted = some (risk,next)) :
    0 ≤ risk ∧ risk ≤ cap ∧ next = held + risk + fee msg ∧
    held < next ∧ next ≤ cash ∧ next < 2^64 := by
  obtain ⟨_,required,value⟩ := exactQuote.mp ok
  obtain ⟨inc,_,fits,lo,hi,eq⟩ := PlacementFunding.bounded (PlacementFunding.decision.mpr required)
  rw [Int.add_zero] at eq
  have le := required.2.2.2.2.2.2.1
  omega

end Program.PlacementCharge
