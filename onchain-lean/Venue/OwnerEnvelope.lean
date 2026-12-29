import Venue.Engine

/-! The two owner handlers consume fixed Borsh prefixes. Keep the raw
wire bytes through signature verification and selector lookup. The core
receives exactly the bytes of the selected argument tuple. -/
namespace Venue.OwnerEnvelope
open Wire CashWire

def arguments (xs : List Raw) (ix : Bytes) : Bytes :=
  if xs.length = 2 then
    if ix.take 8 = [235,101,189,179,81,132,201,101] then ix.take 8
    else if ix.take 8 = [242,30,46,76,108,235,128,181] then ix.take 49
    else ix
  else ix

def checks (r : CashAccounts.Runtime) (now : RiskWire.Clock) (ix : Bytes)
    (xs : List Raw) : List OwnerFault.Rule :=
  match xs with
  | o :: m :: _ :: _ =>
    if ix.take 8 = [235,101,189,179,81,132,201,101] ∨
        (ix.take 8 = [242,30,46,76,108,235,128,181] ∧ 49 ≤ ix.length) then
      [(Owner.margin r o m,.custom 6005),(false,.custom 6000)]
    else OwnerFault.checks r now ix xs
  | _ => OwnerFault.checks r now (arguments xs ix) xs

def dispatch (input : Engine.Inputs) (ix : Bytes) (xs : List Raw) :=
  Engine.dispatch input (arguments xs ix) xs

end Venue.OwnerEnvelope
