import Venue.Engine

/-! The owner and isolated-position handlers consume fixed Borsh prefixes. Keep the raw
wire bytes through signature verification and selector lookup. The core
receives exactly the bytes of the selected argument tuple. -/
namespace Venue.OwnerEnvelope
open Wire CashWire

def transfer (ix : Bytes) : Bool := ix.take 8 == [165,37,22,127,153,115,111,40]

def attach (ix : Bytes) : Bool := ix.take 8 == [116,223,191,72,63,82,23,90]

def arguments (xs : List Raw) (ix : Bytes) : Bytes :=
  if xs.length = 2 then
    if ix.take 8 = [235,101,189,179,81,132,201,101] then ix.take 8
    else if ix.take 8 = [242,30,46,76,108,235,128,181] then ix.take 49
    else ix
  else if xs.length = 3 then
    if ix.take 8 = [59,143,135,241,48,167,78,170] then ix.take 8
    else if ix.take 8 = [32,128,119,131,82,186,232,187] then ix.take 17
    else if transfer ix then ix.take 16
    else if attach ix then ix.take 8
    else ix
  else ix

def child (ix : Bytes) : Bool :=
  ix.take 8 == [59,143,135,241,48,167,78,170] || ix.take 8 == [32,128,119,131,82,186,232,187]

def checks (r : CashAccounts.Runtime) (now : RiskWire.Clock) (ix : Bytes)
    (xs : List Raw) : List OwnerFault.Rule :=
  match xs with
  | o :: m :: p :: tail =>
    if ix.take 8 = [235,101,189,179,81,132,201,101] ∨
        (ix.take 8 = [242,30,46,76,108,235,128,181] ∧ 49 ≤ ix.length) then
      [(Owner.margin r o m,.custom 6005),(false,.custom 6000)]
    else if child ix && !tail.isEmpty then OwnerFault.position r o m p ++ [(false,.custom 6000)]
    else OwnerFault.checks r now (arguments xs ix) xs
  | _ => OwnerFault.checks r now (arguments xs ix) xs

/- Framework failures are observable by clients before the handler runs.
The fixtures use existing schema-7 account images and ordinary signer wallets. -/
def diagnostic (r : CashAccounts.Runtime) (now : RiskWire.Clock) (ix : Bytes)
    (xs : List Raw) : Option (String ⊕ Nat) := Id.run do
  let grant := ix.take 8 == [242,30,46,76,108,235,128,181]
  let isolated := child ix
  if (isolated || transfer ix || attach ix) && xs.length < 3 then return some (.inl "NotEnoughAccountKeys")
  if isolated || transfer ix || attach ix || grant || ix.take 8 == [235,101,189,179,81,132,201,101] then
    let o::m::_ := xs | return some (.inl "NotEnoughAccountKeys")
    if !o.signer then return some (.inl "MissingRequiredSignature")
    if o.account.key == m.account.key then return some (.inr 2040)
    if !m.account.writable then return some (.inr 2000)
    if m.account.program != r.clearing then return some (.inl "IllegalOwner")
    if m.data.length != 1698 || m.data.take 8 != [152,17,142,195,80,196,161,48] then
      return some (.inl "InvalidAccountData")
    if key m 42 != o.account.key then return some (.inl "InvalidSeeds")
    if attach ix then
      let _::_::a::tail := xs | return some (.inl "NotEnoughAccountKeys")
      if !Owner.margin r o m || byte m 78 != 1 then return some (.inr 6006)
      if a.account.key == m.account.key then return some (.inr 2040)
      if a.account.program != r.clearing then return some (.inl "IllegalOwner")
      if a.data.length != 83 || a.data.take 8 != [219,190,213,55,0,227,198,154] then
        return some (.inl "InvalidAccountData")
      if byte a 8 != 7 || key a 10 != key m 10 || byte a 46 != 1 then return some (.inr 6006)
      if !tail.isEmpty then return some (.inr 6000)
    else if isolated then
      let _::_::p::_ := xs | return some (.inl "NotEnoughAccountKeys")
      if !Owner.margin r o m || byte m 78 != 0 || byte m 79 != 0 then return some (.inr 6006)
      if p.account.key == o.account.key || p.account.key == m.account.key then return some (.inr 2040)
      if !p.account.writable then return some (.inr 2000)
      if p.account.program != r.clearing then return some (.inl "IllegalOwner")
      if p.data.length != 157 || p.data.take 8 != [103,169,71,192,114,182,83,62] then
        return some (.inl "InvalidAccountData")
      if key p 10 != m.account.key then return some (.inl "InvalidSeeds")
      if !Owner.isolated r o m p then return some (.inr 6005)
      if ix.take 8 == [32,128,119,131,82,186,232,187] then
        if ix.length < 17 || read ix 16 1 > 1 then return some (.inl "InvalidInstructionData")
    else if !Owner.margin r o m then return some (.inr 6005)
    if transfer ix then
      let _::_::d::tail := xs | return some (.inl "NotEnoughAccountKeys")
      if d.account.key == o.account.key || d.account.key == m.account.key then return some (.inr 2040)
      if !d.account.writable then return some (.inr 2000)
      if d.account.program != r.clearing then return some (.inl "IllegalOwner")
      if d.data.length != 1698 || d.data.take 8 != [152,17,142,195,80,196,161,48] then
        return some (.inl "InvalidAccountData")
      if key d 42 != o.account.key then return some (.inl "InvalidSeeds")
      if !Owner.margin r o d || key m 10 != key d 10 then return some (.inr 6008)
      if ix.length < 16 then return some (.inl "InvalidInstructionData")
      if !tail.isEmpty then return some (.inr 6000)
    if grant && ix.length < 49 then return some (.inl "InvalidInstructionData")
  return match OwnerFault.first (checks r now ix xs) with
    | none => none
    | some .framework => some (.inl "framework")
    | some (.custom n) => some (.inr n)

def dispatch (input : Engine.Inputs) (ix : Bytes) (xs : List Raw) :=
  Engine.dispatch input (arguments xs ix) xs

end Venue.OwnerEnvelope
