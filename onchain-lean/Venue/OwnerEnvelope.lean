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

/- Framework failures are observable by clients before the handler runs.
The fixtures use existing schema-7 account images and ordinary signer wallets. -/
def diagnostic (r : CashAccounts.Runtime) (now : RiskWire.Clock) (ix : Bytes)
    (xs : List Raw) : Option (String ⊕ Nat) := Id.run do
  let grant := ix.take 8 == [242,30,46,76,108,235,128,181]
  if grant || ix.take 8 == [235,101,189,179,81,132,201,101] then
    let o::m::_ := xs | return some (.inl "NotEnoughAccountKeys")
    if !o.signer then return some (.inl "MissingRequiredSignature")
    if o.account.key == m.account.key then return some (.inr 2040)
    if !m.account.writable then return some (.inr 2000)
    if m.account.program != r.clearing then return some (.inl "IllegalOwner")
    if m.data.length != 1698 || m.data.take 8 != [152,17,142,195,80,196,161,48] then
      return some (.inl "InvalidAccountData")
    if key m 42 != o.account.key then return some (.inl "InvalidSeeds")
    if !Owner.margin r o m then return some (.inr 6005)
    if grant && ix.length < 49 then return some (.inl "InvalidInstructionData")
  return match OwnerFault.first (checks r now ix xs) with
    | none => none
    | some .framework => some (.inl "framework")
    | some (.custom n) => some (.inr n)

def dispatch (input : Engine.Inputs) (ix : Bytes) (xs : List Raw) :=
  Engine.dispatch input (arguments xs ix) xs

end Venue.OwnerEnvelope
