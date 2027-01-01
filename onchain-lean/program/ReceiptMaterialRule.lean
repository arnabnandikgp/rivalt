import ReceiptMaterial
import ReceiptFinalRule
import TickMemberFunds
import WideDivide

namespace Program.ReceiptMaterialRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open Governance (field asBytes)
open AdlPermitRule (address pda linked current)
open MarketReservesRule (typed)
open SweepFeesRule (withData)
open FlatDefaultRule (advances advance)
open ReceiptFinalHistorical
open WideDivide (pack)

structure Bundle where
  d : Row
  m : Row
  ma : Row
  ip : Row
  ex : Row
  l : Row
  r : Row
  g : Row
  res : Row
  extra : Bool

def Bundle.list (b : Bundle) :=
  b.d::b.m::b.ma::b.ip::b.ex::b.l::b.r::b.g::(if b.extra then [b.res] else [])

def Bundle.size (b : Bundle) := if b.extra then 9 else 8

def Bundle.cash (b : Bundle) : ReceiptFinalRule.Bundle :=
  ⟨b.d,b.m,b.r,b.r,b.r,b.r,b.l,b.r,b.r,b.r,b.r,b.r,b.r,b.g⟩
def Bundle.adl (b : Bundle) : AdlPermitRule.Bundle :=
  ⟨b.r,b.d,b.m,b.r,b.r,b.r,b.r,b.ma,b.ip,b.r,b.ex,b.r,b.r⟩

def selector : Bytes := [96,150,53,70,129,50,58,220]
abbrev selected (msg : Bytes) := msg.take 8 = selector
def distinct (b : Bundle) := (List.range b.size).all fun i =>
  (List.range i).all fun j => OrderInput.name b.list j != OrderInput.name b.list i

abbrev heads (rt : Runtime) (b : Bundle) :=
  typed rt b.d 82 (encode 8 0x1b7329923fe7bfa7) ∧
  typed rt b.m 83 (encode 8 0x9ac6e30037d5bedb) ∧
  typed rt b.ma 162 (encode 8 0x30a1c450c38e1198) ∧
  162 + Wire.read b.ma.raw.data 150 4 * 96 ≤ b.ma.raw.data.length ∧
  b.ma.raw.account.writable = true ∧
  typed rt b.ip 157 (encode 8 0x3e53b672c047a967) ∧ b.ip.raw.account.writable = true ∧
  typed rt b.ex 124 (encode 8 0xa82d6fe0ceb6c985) ∧ b.ex.raw.account.writable = true ∧
  typed rt b.l 76 (encode 8 0x9b8205a5585c3a7f) ∧ b.l.raw.account.writable = true
abbrev header (rt : Runtime) (b : Bundle) := heads rt b ∧ records rt b.r b.g

abbrev base (rt : Runtime) (b : Bundle) :=
  (pda rt b.d [Creation.seed "domain",field b.d.raw 10 2] ∧ current b.d) ∧
  (pda rt b.m [Creation.seed "market",field b.m.raw 42 4] ∧ linked b.m b.d 10 ∧ current b.m)
abbrev source (rt : Runtime) (b : Bundle) :=
  (rt.env.derive (StartRule.marginSeeds b.ma.raw) = some b.ma.raw.account.key ∧
    linked b.ma b.d 10 ∧ current b.ma ∧ byte b.ma.raw 78 = 0 ∧ byte b.ma.raw 82 = 0 ∧
    Wire.read b.ma.raw.data 80 2 = 0) ∧
  (pda rt b.ip [Creation.seed "iso",address b.ma,field b.m.raw 42 4,field b.ip.raw 42 2] ∧
    linked b.ip b.ma 10 ∧ current b.ip ∧ byte b.ip.raw 44 = 0 ∧ field b.ip.raw 53 4 = field b.m.raw 42 4) ∧
  (pda rt b.ex [Creation.seed "exec",address b.ip] ∧ linked b.ex b.d 42 ∧ linked b.ex b.ip 10 ∧
    current b.ex ∧ byte b.ex.raw 74 = 0 ∧ field b.ex.raw 75 4 = field b.m.raw 42 4)

abbrev frozen (b : Bundle) := byte b.ma.raw 79 ≤ 2 ∧ byte b.ex.raw 81 = 1 ∧
  Wire.read b.ex.raw.data 79 2 = Wire.read b.r.raw.data 78 2 ∧
  byte b.ex.raw 82 = byte b.r.raw 80 ∧ atoms b.ex 83 = atoms b.r 81 ∧
  byte b.ex.raw 91 = byte b.r.raw 89 ∧ atoms b.ex 92 = atoms b.r 90 ∧
  atoms b.ex 100 = atoms b.r 98

abbrev historical (rt : Runtime) (b : Bundle) :=
  SweepFeesRule.ledger rt b.cash.cash.cash ∧ receipt rt b.r ∧ progress rt b.r b.g ∧
  link b.d b.m b.r b.g ∧ frozen b

def residualSeeds (b : Bundle) :=
  [Creation.seed "trader_residual",field b.ma.raw 10 32,field b.ma.raw 42 32,Creation.zeros 2]

abbrev balance (rt : Runtime) (b : Bundle) :=
  b.res.raw.account.writable = true ∧
  (b.res.raw.account.program = rt.env.program ∧ b.res.raw.data.length = 100 ∧
    b.res.raw.data.take 8 = encode 8 0x0e0fb2e4ecaecd73) ∧
  b.res.raw.executable = false ∧ key b.res.raw 10 = key b.ma.raw 10 ∧
  key b.res.raw 42 = key b.ma.raw 42 ∧ current b.res ∧ Wire.read b.res.raw.data 74 2 = 0

abbrev trader (b : Bundle) := byte b.ma.raw 79 = 0
abbrev tail (rt : Runtime) (b : Bundle) :=
  if trader b then atoms b.ip 149 = 0 ∧ b.extra = true ∧
    (rt.find (residualSeeds b)).map Prod.fst = some b.res.raw.account.key ∧ balance rt b
  else b.extra = false
abbrev valid (b : Bundle) :=
  Portfolio.validLeg (Release.leg b.ip.raw) = true ∧
  TickMemberFunds.test (word b.ip.raw 45) (word b.ip.raw 149) = true

abbrev setup (rt : Runtime) (b : Bundle) :=
  header rt b ∧ base rt b ∧ source rt b ∧ historical rt b ∧ valid b ∧ tail rt b

abbrev lots (b : Bundle) := (Release.leg b.ip.raw).q
abbrev funded (b : Bundle) := TickMemberFunds.funds (word b.ip.raw 45) (word b.ip.raw 149)
abbrev cost (b : Bundle) :=
  (Release.leg b.ip.raw).basis - (funded b : Int) - (Release.leg b.ip.raw).trading -
    (Release.leg b.ip.raw).funding - (Release.leg b.ip.raw).checkpoint
abbrev member (b : Bundle) := lots b ≠ 0 ∧ atoms b.ip 137 = 0 ∧
  (lots b < 0 ↔ byte b.r.raw 80 = 1) ∧ byte b.r.raw 89 < 64 ∧
  (if lots b < 0 then lots b * upper b.r < cost b ∧ cost b ≤ lots b * lower b.r
   else lots b * lower b.r ≤ cost b ∧ cost b < lots b * upper b.r)
abbrev value (b : Bundle) := lots b * mark b.r - cost b
abbrev credit (b : Bundle) := (value b).toNat
abbrev cancelled (b : Bundle) := (-value b).toNat
abbrev after (b : Bundle) := net b.g - value b
abbrev progressOK (b : Bundle) :=
  remaining b.g ≠ 0 ∧ paid b.g + credit b ≤ claims b.r ∧
  debt b.g + cancelled b ≤ deficit b.r ∧ (remaining b.g ≠ 1 ∨ after b = 0)
abbrev allowed (b : Bundle) := active b.r b.g ∧ member b ∧ progressOK b
abbrev prior (b : Bundle) := if b.extra then amount b.res 76 else 0
abbrev whole (b : Bundle) := (prior b + credit b)/scale
abbrev dust (b : Bundle) := (prior b + credit b)%scale
abbrev allocated (b : Bundle) := atoms b.l 44 + atoms b.l 52 + atoms b.l 60
abbrev retained (b : Bundle) := b.extra = true → amount b.res 76 < scale ∧ advances b.res 92
abbrev released (b : Bundle) :=
  (b.extra = true → atoms b.ma 83 + whole b ≤ cap) ∧ allocated b ≤ cap ∧ whole b ≤ atoms b.l 60 ∧
  advances b.ma 101 ∧ advances b.ip 129 ∧ advances b.ex 108 ∧ advances b.ex 116 ∧
  advances b.l 68 ∧ advances b.g 95
abbrev accept (rt : Runtime) (msg : Bytes) (b : Bundle) :=
  selected msg ∧ distinct b = true ∧ setup rt b ∧ allowed b ∧ retained b ∧ released b

abbrev parentCredit (b : Bundle) := if b.extra then whole b else 0
abbrev positionCredit (b : Bundle) := if b.extra then 0 else whole b
abbrev positionDust (b : Bundle) := if b.extra then 0 else dust b

def parentImage (b : Bundle) :=
  put (put b.ma.raw.data 83 (encode 8 (atoms b.ma 83 + parentCredit b))) 101 (advance b.ma 101)

def positionImage (b : Bundle) :=
  put (put (put (put (put (put (put (put b.ip.raw.data 45 (encode 8 (positionCredit b))) 57 (encode 8 0))
    65 (encode 16 0)) 81 (encode 16 0)) 97 (encode 16 0))
    113 (encode 16 0)) 129 (advance b.ip 129)) 149 (encode 8 (positionDust b))

def recordImage (b : Bundle) :=
  put (put (put (put (put (put b.ex.raw.data 81 (encode 1 0)) 82 (encode 2 0)) 84 (encode 8 0))
    92 (encode 16 0)) 108 (advance b.ex 108)) 116 (advance b.ex 116)

def cashImage (b : Bundle) :=
  put (put (put b.l.raw.data 44 (encode 8 (atoms b.l 44 + whole b)))
    60 (encode 8 (atoms b.l 60 - whole b))) 68 (advance b.l 68)

def progressImage (b : Bundle) :=
  put (put (put (put (put b.g.raw.data 42 (encode 4 (remaining b.g - 1)))
    46 (encode 16 (pack (after b)))) 62 (encode 16 (paid b.g + credit b)))
    78 (encode 16 (debt b.g + cancelled b))) 95 (advance b.g 95)

def residualImage (b : Bundle) :=
  put (put b.res.raw.data 76 (encode 16 (dust b))) 92 (advance b.res 92)

def result (b : Bundle) : Bundle :=
  {b with ma := withData b.ma (parentImage b), ip := withData b.ip (positionImage b)
          ex := withData b.ex (recordImage b), l := withData b.l (cashImage b)
          g := withData b.g (progressImage b), res := withData b.res (residualImage b)}

def removed (b : Bundle) :=
  encode 8 0x69ba7d4503072022 ++ [7] ++ field b.r.raw 10 36 ++ field b.r.raw 78 2 ++
    address b.ip ++ advance b.ex 108 ++ [1] ++ field b.r.raw 80 10 ++ encode 8 1 ++
    field b.r.raw 98 8 ++ encode 16 (pack (lots b)) ++ encode 16 (pack (cost b)) ++
    encode 16 (funded b) ++ [0]

def settled (b : Bundle) :=
  encode 8 0xd89a3229313b32ea ++ [7] ++ field b.r.raw 10 36 ++ address b.r ++ address b.ip ++
    encode 8 (atoms b.ip 57) ++ encode 16 (credit b) ++ encode 16 (cancelled b) ++
    encode 16 (pack (after b)) ++ encode 4 (remaining b.g - 1) ++ advance b.g 95 ++
    encode 16 (pack (-value b)) ++ encode 16 (pack (-(credit b : Int))) ++
    encode 16 (pack (-(cancelled b : Int)))

def unpack : List Row → Option Bundle
  | [d,m,ma,ip,ex,l,r,g] => some ⟨d,m,ma,ip,ex,l,r,g,g,false⟩
  | [d,m,ma,ip,ex,l,r,g,res] => some ⟨d,m,ma,ip,ex,l,r,g,res,true⟩
  | _ => none

set_option synthInstance.maxSize 16384 in
instance (rt : Runtime) (b : Bundle) : Decidable (setup rt b) := by
  unfold setup
  infer_instance

set_option synthInstance.maxSize 16384 in
instance (b : Bundle) : Decidable (allowed b) := by
  unfold allowed
  infer_instance

set_option synthInstance.maxSize 16384 in
instance (b : Bundle) : Decidable (released b) := by
  unfold released
  infer_instance

def attempt (rt : Runtime) (msg : Bytes) (input : List Row) :
    Option (List Row × List Bytes) := do
  let b ← unpack input
  guard (accept rt msg b)
  return ((result b).list,[removed b,settled b])

end Program.ReceiptMaterialRule
