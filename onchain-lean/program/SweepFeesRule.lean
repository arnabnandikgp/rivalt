import SweepFees
import TopUpInsuranceRule
import Venue.Activation

namespace Program.SweepFeesRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open Governance (asBytes field)
open MarketReservesRule (typed)

structure Bundle where
  d : Row
  m : Row
  i : Row
  mint : Row
  a : Row
  v : Row
  l : Row
  x : Row
  w : Row
  f : Row
  tok : Row
  c0 : Row
  c1 : Row
  c2 : Row
  c3 : Row

def Bundle.list (b : Bundle) :=
  [b.d,b.m,b.i,b.mint,b.a,b.v,b.l,b.x,b.w,b.f,b.tok,b.c0,b.c1,b.c2,b.c3]

def Bundle.ins (b : Bundle) : TopUpInsuranceRule.Bundle :=
  ⟨b.x,b.d,b.m,b.i,b.mint,b.a,b.v,b.w,b.tok⟩

def selector : Bytes := [175,225,98,71,118,66,34,148]
abbrev selected (msg : Bytes) := 8 ≤ msg.length ∧ msg.take 8 = selector

def distinct (b : Bundle) := (List.range 15).all fun i =>
  (List.range i).all fun j => OrderInput.name b.list j != OrderInput.name b.list i

abbrev lanes (rt : Runtime) (b : Bundle) :=
  typed rt b.l 76 [127,58,92,88,165,5,130,155] ∧ b.l.raw.account.writable = true ∧
  typed rt b.f 69 [231,187,47,162,156,68,221,219] ∧ b.f.raw.account.writable = true

abbrev header (rt : Runtime) (b : Bundle) :=
  TopUpInsuranceRule.typed rt b.ins ∧ TopUpInsuranceRule.assets b.ins ∧ lanes rt b

def marketSeeds (b : Bundle) :=
  [Creation.seed "fee",field b.m.raw 42 4,Creation.zeros 2,[byte b.f.raw 9]]

def cashSeeds (b : Bundle) :=
  [Creation.seed "cash",field b.d.raw 10 2,Creation.zeros 2,[byte b.l.raw 9]]

def signerSeeds (b : Bundle) :=
  [Creation.seed "vault_auth",field b.d.raw 10 2,Creation.zeros 2,[byte b.d.raw 77]]

def vaultSeeds (b : Bundle) :=
  [Creation.seed "vault",field b.d.raw 10 2,Creation.zeros 2,asBytes b.mint.raw.account.key,
    [byte b.d.raw 76]]

abbrev tied (r owner : Row) :=
  key r.raw 10 = owner.raw.account.key ∧ byte r.raw 8 = 7 ∧ Wire.read r.raw.data 42 2 = 0

abbrev ledger (rt : Runtime) (b : Bundle) :=
  tied b.l b.d ∧ rt.env.derive (cashSeeds b) = some b.l.raw.account.key

abbrev vault (rt : Runtime) (b : Bundle) :=
  key b.d.raw 44 = b.w.raw.account.key ∧
  rt.env.derive (signerSeeds b) = some b.x.raw.account.key ∧
  rt.env.derive (vaultSeeds b) = some b.w.raw.account.key

abbrev fees (rt : Runtime) (b : Bundle) :=
  rt.env.derive (marketSeeds b) = some b.f.raw.account.key ∧ tied b.f b.m

abbrev parents (rt : Runtime) (b : Bundle) :=
  TopUpInsuranceRule.parents rt b.ins ∧ TopUpInsuranceRule.reserve rt b.ins ∧
  ledger rt b ∧ vault rt b ∧ fees rt b ∧ TopUpInsuranceRule.accounts b.ins

/-- Only the clearing program and the runtime's canonical lookup service
participate in this projection to the activation counter contract. -/
def environment (rt : Runtime) : Governance.Env :=
  ⟨⟨rt.env.program,CreateDomainToken.classic,fun _ _ => none⟩,rt.find,⟨0,0⟩⟩

abbrev counter (rt : Runtime) (r : Row) :=
  r.raw.account.writable = true ∧ r.raw.account.program = rt.env.program ∧ r.raw.executable = false ∧
  r.raw.data.length = 59 ∧ r.raw.data.take 8 = [15,201,31,208,152,158,108,30]

abbrev set (rt : Runtime) (b : Bundle) :=
  counter rt b.c0 ∧ counter rt b.c1 ∧ counter rt b.c2 ∧ counter rt b.c3

abbrev counters (rt : Runtime) (b : Bundle) :=
  set rt b ∧ Activation.counters (environment rt) b.m.raw
    [b.c0.raw,b.c1.raw,b.c2.raw,b.c3.raw] = true

abbrev cap : Nat := 10^15
abbrev active (b : Bundle) := Wire.read b.l.raw.data 44 8
abbrev posted (b : Bundle) := Wire.read b.l.raw.data 52 8
abbrev settled (b : Bundle) := Wire.read b.l.raw.data 60 8
abbrev allocated (b : Bundle) := active b + posted b + settled b
abbrev accrued (b : Bundle) := Wire.read b.f.raw.data 52 8
abbrev protocol (b : Bundle) := Wire.read b.f.raw.data 44 8
abbrev carry (b : Bundle) := (byte b.f.raw 60).toNat
abbrev funded (b : Bundle) := Wire.read b.i.raw.data 76 8
abbrev physical (b : Bundle) := Wire.read b.v.raw.data 64 8
abbrev source (b : Bundle) := Wire.read b.w.raw.data 64 8
abbrev count (c : Row) := Wire.read c.raw.data 43 8
abbrev atoms (b : Bundle) := count b.c0 + count b.c1 + count b.c2 + count b.c3
abbrev units (b : Bundle) := atoms b + carry b
abbrev share (b : Bundle) := units b / 4
abbrev retained (b : Bundle) := atoms b - share b
abbrev fraction (b : Bundle) := units b % 4
abbrev payout (b : Bundle) := accrued b + share b
abbrev amount (b : Bundle) := UInt64.ofNat (payout b)
abbrev iseq (b : Bundle) := Wire.read b.i.raw.data 84 8
abbrev lseq (b : Bundle) := Wire.read b.l.raw.data 68 8
abbrev fseq (b : Bundle) := Wire.read b.f.raw.data 61 8

abbrev accounting (b : Bundle) :=
  atoms b ≤ active b ∧ allocated b ≤ cap ∧ carry b < 4 ∧ protocol b+retained b < 2^64 ∧
  0 < payout b ∧ payout b ≤ posted b + atoms b ∧ allocated b ≤ source b ∧
  funded b ≤ physical b ∧ funded b+payout b ≤ cap

abbrev bounds (b : Bundle) := physical b+payout b < 2^64 ∧ iseq b+1 < 2^64 ∧
  lseq b+1 < 2^64 ∧ fseq b+1 < 2^64

abbrev token (b : Bundle) := byte b.v.raw 108 = 1 ∧ byte b.w.raw 108 = 1 ∧ byte b.mint.raw 44 = 6

abbrev proposed (rt : Runtime) (msg : Bytes) (b : Bundle) :=
  selected msg ∧ distinct b = true ∧ header rt b ∧ parents rt b ∧ counters rt b ∧ accounting b

abbrev admit (rt : Runtime) (msg : Bytes) (b : Bundle) := proposed rt msg b ∧ token b ∧ bounds b

def debit (b : Bundle) :=
  put (put (put b.l.raw.data 44 (encode 8 (active b-atoms b))) 52
    (encode 8 (posted b+atoms b-payout b))) 68 (encode 8 (lseq b+1))

def classified (b : Bundle) :=
  put (put (put (put b.f.raw.data 44 (encode 8 (protocol b+retained b))) 52
    (encode 8 0)) 60 [UInt8.ofNat (fraction b)]) 61 (encode 8 (fseq b+1))

def withData (r : Row) (bytes : Bytes) := {r with raw := {r.raw with data := bytes}}
def zero (r : Row) := withData r (put (put r.raw.data 43 (encode 8 0)) 51 (encode 8 0))

def result (b : Bundle) : Bundle :=
  let y := TopUpInsuranceRule.result b.ins (amount b)
  {b with
    i := y.ins
    v := y.vault
    w := y.source
    l := withData b.l (debit b)
    f := withData b.f (classified b)
    c0 := zero b.c0
    c1 := zero b.c1
    c2 := zero b.c2
    c3 := zero b.c3}

def call (b : Bundle) : CashEntry.Call :=
  ⟨b.tok.raw.account.key,b.w.raw.account.key,b.mint.raw.account.key,b.v.raw.account.key,
    b.x.raw.account.key,some (.vaultAuth (UInt16.ofNat (Wire.read b.d.raw.data 10 2)) 0,
      byte b.d.raw 77),amount b,6⟩

def folded (b : Bundle) :=
  encode 8 0x0bc4284d0d8079ef ++ [7] ++ field b.m.raw 42 4 ++ asBytes b.d.raw.account.key ++
    encode 8 (atoms b) ++ [byte b.f.raw 60,UInt8.ofNat (fraction b)] ++
    encode 8 (retained b) ++ encode 8 (share b)

def swept (b : Bundle) :=
  encode 8 0xaccaaa4a8873da60 ++ [7] ++ asBytes b.d.raw.account.key ++ field b.m.raw 42 4 ++
    field b.f.raw 42 2 ++ encode 8 (payout b) ++ asBytes b.w.raw.account.key ++
    asBytes b.v.raw.account.key ++ encode 8 (funded b+payout b) ++
    encode 8 (protocol b+retained b) ++ [UInt8.ofNat (fraction b)] ++
    encode 8 (source b-payout b) ++ encode 8 (physical b+payout b) ++
    encode 8 (fseq b+1) ++ encode 8 (iseq b+1)

def events (b : Bundle) := [folded b,swept b]

def unpack : List Row → Option Bundle
  | [d,m,i,mint,a,v,l,x,w,f,tok,c0,c1,c2,c3] => some ⟨d,m,i,mint,a,v,l,x,w,f,tok,c0,c1,c2,c3⟩
  | _ => none

instance (rt : Runtime) (b : Bundle) : Decidable (header rt b) :=
  inferInstanceAs (Decidable (TopUpInsuranceRule.typed rt b.ins ∧ TopUpInsuranceRule.assets b.ins ∧ lanes rt b))
instance (rt : Runtime) (b : Bundle) : Decidable (parents rt b) :=
  inferInstanceAs (Decidable (TopUpInsuranceRule.parents rt b.ins ∧ TopUpInsuranceRule.reserve rt b.ins ∧
    ledger rt b ∧ vault rt b ∧ fees rt b ∧ TopUpInsuranceRule.accounts b.ins))
instance (rt : Runtime) (b : Bundle) : Decidable (counters rt b) :=
  inferInstanceAs (Decidable (set rt b ∧ Activation.counters (environment rt) b.m.raw
    [b.c0.raw,b.c1.raw,b.c2.raw,b.c3.raw] = true))

def called (rt : Runtime) (msg : Bytes) (input : List Row) : Option CashEntry.Call := do
  let b ← unpack input
  guard (proposed rt msg b)
  return call b

def attempt (rt : Runtime) (msg : Bytes) (input : List Row) : Option (List Row × List Bytes) := do
  let b ← unpack input
  guard (admit rt msg b)
  return ((result b).list,events b)

end Program.SweepFeesRule
