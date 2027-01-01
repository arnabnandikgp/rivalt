import StartRule
import CreateDomainToken

namespace Program.MarketReservesRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open Governance (field asBytes)

structure Bundle where
  g : Row
  cfg : Row
  domain : Row
  market : Row
  mint : Row
  auth : Row
  vault : Row
  ins : Row
  fees : Row
  pool : Row
  token : Row
  sys : Row

def rows (b : Bundle) :=
  [b.g,b.cfg,b.domain,b.market,b.mint,b.auth,b.vault,
    b.ins,b.fees,b.pool,b.token,b.sys]

structure Bumps where
  vault : UInt8
  ins : UInt8
  fees : UInt8
  pool : UInt8
  auth : UInt8

def selector : Bytes := [185,28,133,64,95,170,141,72]

abbrev selected (msg : Bytes) := msg.take 8 = selector

def mid (b : Bundle) := field b.market.raw 42 4

def vaultSeeds (b : Bundle) :=
  [Creation.seed "ins_vault",mid b,asBytes b.mint.raw.account.key]
def insSeeds (b : Bundle) := [Creation.seed "ins",mid b]
def authSeeds (b : Bundle) := [Creation.seed "ins_auth",mid b]
def feeSeeds (b : Bundle) := [Creation.seed "fee",mid b,[0,0]]
def poolSeeds (b : Bundle) := [Creation.seed "settle",mid b,[0,0]]

abbrev typed (rt : StartRule.Runtime) (r : Row) (size : Nat) (tag : Bytes) :=
  r.funds ≠ 0 ∧ r.raw.account.program = rt.env.program ∧ size ≤ r.raw.data.length ∧
  r.raw.data.take 8 = tag

/-- The unchecked authority can also refer to a preceding read-only
row. Its canonical address is checked after initialization. -/
def fixed (b : Bundle) :=
  [b.g,b.cfg,b.domain,b.market,b.mint,b.vault,b.ins,b.fees,b.pool,b.token,b.sys]

abbrev distinct (b : Bundle) :=
  ((fixed b).map (·.raw.account.key)).Nodup ∧
    b.auth.raw.account.key ∉ [b.g.raw.account.key,b.vault.raw.account.key,b.ins.raw.account.key,
      b.fees.raw.account.key,b.pool.raw.account.key,b.token.raw.account.key,b.sys.raw.account.key]

abbrev header (rt : StartRule.Runtime) (b : Bundle) :=
  b.g.raw.signer = true ∧ b.g.raw.account.writable = true ∧
  typed rt b.cfg 42 [45,39,101,43,115,72,131,40] ∧
  typed rt b.domain 82 [167,191,231,63,146,41,115,27] ∧
  typed rt b.market 83 [219,190,213,55,0,227,198,154] ∧
  b.token.raw.account.key = CreateDomainToken.classic ∧ b.token.raw.executable = true ∧
  b.sys.raw.account.key = 0 ∧ b.sys.raw.executable = true ∧
  b.mint.raw.account.program = CreateDomainToken.classic ∧ b.mint.raw.data.length = 82

abbrev parents (rt : StartRule.Runtime) (b : Bundle) :=
  rt.env.derive [Creation.seed "cfg",[byte b.cfg.raw 9]] = some b.cfg.raw.account.key ∧
  key b.cfg.raw 10 = b.g.raw.account.key ∧ byte b.cfg.raw 8 = 7 ∧
  rt.env.derive [Creation.seed "domain",field b.domain.raw 10 2,[byte b.domain.raw 9]] =
    some b.domain.raw.account.key ∧ byte b.domain.raw 8 = 7 ∧
  rt.env.derive [Creation.seed "market",mid b,[byte b.market.raw 9]] = some b.market.raw.account.key ∧
  key b.market.raw 10 = b.domain.raw.account.key ∧ byte b.market.raw 8 = 7 ∧
  key b.domain.raw 12 = b.mint.raw.account.key

def price (rt : StartRule.Runtime) (r : Row) (space : Nat) :=
  (space+128)*rt.rate - r.funds.toNat

def total (rt : StartRule.Runtime) (b : Bundle) :=
  price rt b.vault 165 + price rt b.ins 92 + price rt b.fees 69 + price rt b.pool 88

abbrev vacant (r : Row) :=
  r.raw.account.writable = true ∧ r.raw.account.program = 0 ∧ r.raw.data = [] ∧ r.raw.executable = false

abbrev allowed (rt : StartRule.Runtime) (b : Bundle) :=
  vacant b.vault ∧ vacant b.ins ∧ vacant b.fees ∧ vacant b.pool ∧ total rt b ≤ b.g.funds.toNat

def bumps (rt : StartRule.Runtime) (b : Bundle) : Option Bumps := do
  let v ← rt.find (vaultSeeds b)
  let i ← rt.find (insSeeds b)
  let f ← rt.find (feeSeeds b)
  let p ← rt.find (poolSeeds b)
  let a ← rt.find (authSeeds b)
  guard (v.1 = b.vault.raw.account.key ∧ i.1 = b.ins.raw.account.key ∧ f.1 = b.fees.raw.account.key ∧
    p.1 = b.pool.raw.account.key ∧ a.1 = b.auth.raw.account.key)
  return ⟨v.2,i.2,f.2,p.2,a.2⟩

def vault (b : Bundle) :=
  CreateDomainHost.physical b.mint.raw.account.key b.auth.raw.account.key

def insurance (b : Bundle) (k : Bumps) : Bytes :=
  [136,154,147,167,3,11,151,225,7,k.ins] ++ asBytes b.market.raw.account.key ++
    asBytes b.vault.raw.account.key ++ [k.vault,k.auth] ++ Creation.zeros 8 ++ encode 8 1

def fees (b : Bundle) (k : Bumps) : Bytes :=
  [231,187,47,162,156,68,221,219,7,k.fees] ++ asBytes b.market.raw.account.key ++
    Creation.zeros 19 ++ encode 8 1

def settlement (b : Bundle) (k : Bumps) : Bytes :=
  [26,72,44,58,203,99,183,81,7,k.pool] ++ asBytes b.domain.raw.account.key ++
    mid b ++ Creation.zeros 42

def created (rt : StartRule.Runtime) (row : Row) (owner : Key) (space : Nat) (payload : Bytes) : Row :=
  ⟨{row.raw with account := {row.raw.account with program := owner}, data := payload},
    UInt64.ofNat (row.funds.toNat + price rt row space)⟩

def result (rt : StartRule.Runtime) (b : Bundle) (k : Bumps) : Bundle :=
  {b with
    g := {b.g with funds := UInt64.ofNat (b.g.funds.toNat - total rt b)}
    vault := created rt b.vault CreateDomainToken.classic 165 (vault b)
    ins := created rt b.ins rt.env.program 92 (insurance b k)
    fees := created rt b.fees rt.env.program 69 (fees b k)
    pool := created rt b.pool rt.env.program 88 (settlement b k)}

def attempt (rt : StartRule.Runtime) (msg : Bytes) (input : List Row) : Option (List Row) := do
  let [g,cfg,domain,market,mint,auth,vault,ins,fees,pool,token,sys] := input | none
  let b : Bundle := ⟨g,cfg,domain,market,mint,auth,vault,ins,fees,pool,token,sys⟩
  guard (selected msg ∧ distinct b ∧ header rt b ∧ allowed rt b ∧ parents rt b)
  let k ← bumps rt b
  return rows (result rt b k)

def commit (rt : StartRule.Runtime) (msg : Bytes) (input : List Row) : Option (List Row) := do
  let out ← attempt rt msg input
  let payer::_ := input | none
  let after::_ := out | none
  guard (after.funds = payer.funds ∨ after.funds = 0 ∨ 128 * rt.rate ≤ after.funds.toNat)
  return out

end Program.MarketReservesRule
