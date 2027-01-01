import MarketReservesRule
import TradeDecision
import TickCellGuard
import CancelPriorGate
import CancelHealth

namespace Program.AdlPermitExposure
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open Venue.Tick (Member Cell Location contribution atTick consistent envelope)
open TickMemberFunds (test funds)
open Venue.Release (leg)

/-- The historical case is only a binding and prior evidence. Revalue
the live generation with its own remainder and current funding index. -/
def row (ip risk : Raw) : Portfolio.Row :=
  ⟨UInt32.ofNat (Wire.read ip.data 53 4),leg ip,
    RiskWire.signed risk.data 135 16 * Portfolio.quantum,RiskWire.signed risk.data 181 16,
    Wire.read risk.data 177 2,Wire.read risk.data 179 2⟩

def equity (ip risk : Raw) : Int :=
  (funds (word ip 45) (word ip 149) : Int) + CancelHealth.claim (row ip risk)

def member (ip : Raw) := contribution (leg ip) (word ip 45).toNat (word ip 149).toNat

def loc (ip layout : Raw) := atTick (member ip) (word layout 46).toNat

def subtract (c : Cell) (x : Member) : Cell :=
  ⟨⟨c.q-x.q,c.weight-x.weight,c.cash-x.cash⟩,c.count-1,c.generation,c.whole⟩

/-- The witness indicates that this contribution can be removed.
The separate whole-atom array only participates in a later write. -/
abbrev removable (c : Cell) (x : Member) (gen : Nat) :=
  0 < c.count ∧ c.generation = gen ∧ consistent c = true ∧ (c.q < 0 ↔ x.q < 0) ∧
    x.cash ≤ c.cash ∧ -(2^127) ≤ c.weight-x.weight ∧ c.weight-x.weight < 2^127 ∧
    consistent (subtract c x) = true ∧
    ((subtract c x).count ≠ 0 → ((subtract c x).q < 0 ↔ x.q < 0)) ∧
    envelope (subtract c x) = true

def seeds (rec : Raw) (x : Location) :=
  [Creation.seed "tick",field rec 75 4,[x.side],field rec 79 2,Cross.enc 8 x.page]

abbrev page (rt : Runtime) (r p : Raw) (x : Location) :=
  rt.find (seeds r x) = some (p.account.key,byte p 9) ∧ p.account.program = rt.env.program ∧
  p.executable = false ∧ p.data.length = 4393 ∧ p.data.take 8 = [238,177,195,156,207,197,64,131] ∧
  byte p 8 = 7 ∧ field p 10 4 = field r 75 4 ∧ byte p 14 = x.side ∧
  field p 15 2 = field r 79 2 ∧ field p 17 8 = Cross.enc 8 x.page ∧ word p 25 = 1 ∧
  (Wire.read p.data 33 8).testBit x.offset = decide (0 < (TickCell.entry p x.offset).count)

abbrev indexed (r l : Raw) (x : Location) :=
  0 < word l 46 ∧ (word l 46).toNat ≤ 10^15 ∧ -(2^63) ≤ x.page ∧ x.page < 2^63 ∧
  byte r 81 = 1 ∧ byte r 82 = x.side ∧ field r 83 8 = Cross.enc 8 x.page ∧
  byte r 91 = UInt8.ofNat x.offset ∧ word r 92 = 1 ∧ 0 < word r 100

abbrev aligned (r l : Raw) := Wire.read r.data 79 2 < Wire.read l.data 54 2

def witnessed (rt : Runtime) (ip l r : Raw) : List Row → Bool
  | [] => decide (byte r 81 = 2 ∧ word r 92 = 0 ∧ word r 100 = 0 ∧ Wire.read ip.data 145 4 ≠ 0)
  | [a] => let x := loc ip l
           decide (Wire.read ip.data 145 4 = 0 ∧ indexed r l x ∧ page rt r a.raw x ∧
             removable (TickCell.entry a.raw x.offset) (member ip) (word r 100).toNat)
  | _ => false

abbrev eligible (rt : Runtime) (slot : UInt64) (st risk ip l r : Raw) (rest : List Row) :=
  TradeDecision.outcome st risk slot.toNat rt.now = none ∧ Portfolio.validLeg (leg ip) = true ∧
  test (word ip 45) (word ip 149) = true ∧ aligned r l ∧ witnessed rt ip l r rest = true ∧
  equity ip risk < 0

end Program.AdlPermitExposure
