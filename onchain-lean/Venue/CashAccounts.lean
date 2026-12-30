import Venue.Transfer

/-! Decoded schema-7 Cash context. The runtime supplies the signed and writable
bits, typed data and program-derived addresses under the clearing identity. -/
namespace Venue.CashAccounts

abbrev Key := BitVec 256

inductive Seed where
  | domain (id : UInt16)
  | market (id : UInt32)
  | margin (owner : Key) (id : UInt32)
  | isolated (margin : Key) (market : UInt32) (subId : UInt16)
  | cash (domain shard : UInt16)
  | vaultAuth (domain shard : UInt16)
  | vault (domain shard : UInt16) (mint : Key)
  deriving DecidableEq

structure Runtime where
  clearing : Key
  token : Key
  derive : Seed → UInt8 → Option Key

structure Account where
  key : Key
  program : Key
  writable : Bool

structure Token where
  account : Account
  mint : Key
  authority : Key

structure Context where
  owner : Key
  signed : Bool
  domain : Account
  domainId : UInt16
  domainBump : UInt8
  domainVersion : UInt8
  domainMint : Key
  domainVault : Key
  margin : Account
  marginId : UInt32
  marginBump : UInt8
  marginVersion : UInt8
  marginOwner : Key
  marginDomain : Key
  closed : UInt8
  ledger : Account
  ledgerBump : UInt8
  ledgerVersion : UInt8
  ledgerDomain : Key
  shard : UInt16
  mint : Account
  authority : Key
  signerBump : UInt8
  vault : Token
  vaultBump : UInt8
  wallet : Token
  tokenProgram : Key
  executable : Bool

def check (r : Runtime) (c : Context) : Bool :=
  c.signed && c.executable && c.tokenProgram == r.token &&
  c.domain.program == r.clearing && c.margin.program == r.clearing &&
  c.ledger.program == r.clearing && c.domainVersion == 7 &&
  c.marginVersion == 7 && c.ledgerVersion == 7 && c.closed == 0 && c.shard == 0 &&
  c.margin.writable && c.ledger.writable && c.vault.account.writable && c.wallet.account.writable &&
  c.marginOwner == c.owner && c.marginDomain == c.domain.key && c.ledgerDomain == c.domain.key &&
  c.mint.program == r.token && c.mint.key == c.domainMint &&
  c.vault.account.program == r.token && c.wallet.account.program == r.token &&
  c.vault.account.key == c.domainVault && c.wallet.account.key != c.vault.account.key &&
  c.vault.mint == c.mint.key && c.wallet.mint == c.mint.key &&
  c.vault.authority == c.authority && c.wallet.authority == c.owner &&
  r.derive (.domain c.domainId) c.domainBump == some c.domain.key &&
  r.derive (.margin c.owner c.marginId) c.marginBump == some c.margin.key &&
  r.derive (.cash c.domainId 0) c.ledgerBump == some c.ledger.key &&
  r.derive (.vaultAuth c.domainId 0) c.signerBump == some c.authority &&
  r.derive (.vault c.domainId 0 c.mint.key) c.vaultBump == some c.vault.account.key

/-- State relationships are stated through the domain, independent of the order
and intermediate key comparisons in the checker. -/
def authorized (r : Runtime) (c : Context) : Prop :=
  c.signed ∧ c.marginOwner = c.owner ∧ c.wallet.authority = c.marginOwner ∧
  c.marginDomain = c.domain.key ∧ c.ledgerDomain = c.marginDomain ∧
  c.executable ∧ c.tokenProgram = r.token ∧
  c.domain.program = r.clearing ∧ c.margin.program = r.clearing ∧ c.ledger.program = r.clearing ∧
  c.domainVersion = 7 ∧ c.marginVersion = 7 ∧ c.ledgerVersion = 7 ∧ c.closed = 0 ∧ c.shard = 0 ∧
  c.margin.writable ∧ c.ledger.writable ∧ c.vault.account.writable ∧ c.wallet.account.writable ∧
  c.mint.program = r.token ∧ c.vault.account.program = r.token ∧ c.wallet.account.program = r.token ∧
  c.mint.key = c.domainMint ∧ c.vault.mint = c.domainMint ∧ c.wallet.mint = c.domainMint ∧
  c.vault.account.key = c.domainVault ∧ c.wallet.account.key ≠ c.domainVault ∧
  c.vault.authority = c.authority ∧
  r.derive (.domain c.domainId) c.domainBump = some c.domain.key ∧
  r.derive (.margin c.marginOwner c.marginId) c.marginBump = some c.margin.key ∧
  r.derive (.cash c.domainId c.shard) c.ledgerBump = some c.ledger.key ∧
  r.derive (.vaultAuth c.domainId c.shard) c.signerBump = some c.vault.authority ∧
  r.derive (.vault c.domainId c.shard c.domainMint) c.vaultBump = some c.domainVault

theorem check_iff (r : Runtime) (c : Context) : check r c = true ↔ authorized r c := by
  simp only [check, authorized, Bool.and_eq_true, beq_iff_eq, bne_iff_ne]
  constructor <;> intro h <;> grind

end Venue.CashAccounts
