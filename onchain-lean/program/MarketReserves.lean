import PrefundFee

/-! Schema 7 local unified. Each System call is provisional until the
parent constraints, surplus-account check and transaction rent check.
No token funding or fee classification occurs during initialization. -/
namespace Program.MarketReserves
open LeanSVM Owner
open AccountView (keyPtr ownerPtr dataPtr nextCursor isExecutable dataLen)

@[noinline] def record (p pid size tag : Ptr) : SolanaM Unit := do
  let marker ← rawLoadU8 p
  requireNonDup p (if marker == 0 then 2040 else Err.invalidAccountData)
  SolanaM.require ((← AccountView.lamports p) != 0) Err.uninitializedAccount
  requireKeyEq (ownerPtr p) pid Err.illegalOwner
  let n ← dataLen p
  SolanaM.require (n >= 8) Err.accountDataTooSmall
  check (n >= size)
  check ((← loadU64 (dataPtr p) 0) == tag)

@[noinline] def tokenCheck (tok : Ptr) : SolanaM Unit := do
  let k := keyPtr tok
  let a ← loadU64 k 0
  let b ← loadU64 k 8
  let c ← loadU64 k 16
  let d ← loadU64 k 24
  SolanaM.require (a == CPI.TOKEN_PROG_W0 && b == CPI.TOKEN_PROG_W1 &&
    c == CPI.TOKEN_PROG_W2 && d == CPI.TOKEN_PROG_W3) 2007
  check (← isExecutable tok)

@[inline] def program (p : Ptr) : SolanaM Unit := do
  let i ← rawLoadU8 p
  requireNonDup p (if i == 0 || (i >= 6 && i <= 9) then 2040
    else if i == 10 then Err.incorrectProgramId else 2007)

@[noinline] def typed (g cfg domain market pid : Ptr) : SolanaM Unit := do
  requireSigner g
  requireWritable g Err.missingRequiredSignature
  record cfg pid 42 0x288348732b65272d
  record domain pid 82 0x1b7329923fe7bfa7
  record market pid 83 0x9ac6e30037d5bedb

@[noinline] def destinations (mint auth vault ins fees pool : Ptr) : SolanaM Unit := do
  let n ← rawLoadU8 mint
  requireNonDup mint (if n == 0 then 2040 else Err.illegalOwner)
  SolanaM.require ((← rawLoadU8 auth) != 0) 2040
  requireNonDup vault 2040
  requireNonDup ins 2040
  requireNonDup fees 2040
  requireNonDup pool 2040

@[noinline] def programs (mint token sys : Ptr) : SolanaM Unit := do
  program token
  program sys
  tokenCheck token
  PrefundFee.system sys
  requireKeyEq (ownerPtr mint) (keyPtr token) Err.illegalOwner
  check ((← dataLen mint) == 82)

@[inline] def headers (g cfg domain market mint auth vault ins fees pool token sys pid : Ptr) : SolanaM Unit := do
  typed g cfg domain market pid
  destinations mint auth vault ins fees pool
  programs mint token sys

@[inline] def resolve (p c d m mint : Ptr) : SolanaM Ptr := do
  let i ← rawLoadU8 p
  return if i == 1 then c else if i == 2 then d else if i == 3 then m else if i == 4 then mint else p

/-- All four destinations use the same System contract. The vault
belongs to Token even though clearing derives and signs for its PDA. -/
@[noinline] def pay (g dst sys owner space buf current : Ptr) : SolanaM Unit := do
  if current == 0 then
    ProducerEnroll.fresh dst sys
    Create.invoke g dst sys owner space buf
  else
    Prefund.invoke g dst sys owner space buf current

@[inline] def allocate (g dst sys pid owner space buf count : Ptr) : SolanaM UInt8 := do
  let current ← AccountView.lamports dst
  let bump ← MakerInit.derive dst pid buf count
  pay g dst sys owner space buf current
  return bump

@[inline] def seeds (m tag width extra size : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 160
  storeU64 buf 145 tag
  storeU32 buf 153 0x74
  seed buf 0 (buf+145) width
  seed buf 16 (dataPtr m+42) 4
  seed buf 32 extra size
  return buf

@[noinline] def vaultAccount (g market mint vault token sys pid : Ptr) : SolanaM UInt8 := do
  let buf ← seeds market 0x6c7561765f736e69 9 (keyPtr mint) 32
  allocate g vault sys pid (keyPtr token) 165 buf 3

@[inline] def vaultOpen (g market mint auth vault token sys pid : Ptr) : SolanaM UInt8 := do
  let b ← vaultAccount g market mint vault token sys pid
  CPI.tokenInitializeAccount3 token vault mint (keyPtr auth)
  return b

@[noinline] def insOpen (g market ins sys pid : Ptr) : SolanaM UInt8 := do
  let buf ← seeds market 0x736e69 3 0 0
  allocate g ins sys pid pid 92 buf 2

@[inline] def lane (g market dst sys pid tag width space : Ptr) : SolanaM UInt8 := do
  let buf ← stackAlloc 160
  storeU64 buf 145 tag
  storeU64 buf 80 0
  seed buf 0 (buf+145) width
  seed buf 16 (dataPtr market+42) 4
  seed buf 32 (buf+80) 2
  allocate g dst sys pid pid space buf 3

@[noinline] def feeOpen (g market fees sys pid : Ptr) : SolanaM UInt8 :=
  lane g market fees sys pid 0x656566 3 69

@[noinline] def poolOpen (g market pool sys pid : Ptr) : SolanaM UInt8 :=
  lane g market pool sys pid 0x656c74746573 6 88

@[noinline] def parents (g cfg domain market mint pid : Ptr) : SolanaM Unit := do
  FirmEnroll.protocol g cfg pid
  ProducerEnroll.domain domain pid
  FeeOpen.address market pid
  requireKeyEq (dataPtr market+10) (keyPtr domain) 2001
  SolanaM.require ((← loadU8 (dataPtr market) 8) == 7) 6004
  requireKeyEq (dataPtr domain+12) (keyPtr mint) 6003

@[noinline] def authority (market auth pid : Ptr) : SolanaM UInt8 := do
  let buf ← seeds market 0x687475615f736e69 8 0 0
  MakerInit.derive auth pid buf 2

def extra (cursor remaining : Ptr) : SolanaM Unit := do
  if h : remaining = 0 then
    SolanaM.fail 6000
  else
    let next ← nextCursor cursor
    let i ← rawLoadU8 next
    SolanaM.require (!(i == 0 || (i >= 6 && i <= 9))) 2040
    extra next (remaining-1)
termination_by remaining.toNat
decreasing_by
  have nz : remaining.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (remaining - 1).toNat < remaining.toNat
  rw [UInt64.toNat_sub_of_le, one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one]; omega)

@[noinline] def insurance (dst m v : Ptr) (ib vb ab : UInt8) : SolanaM Unit := do
  Create.init dst 0xe1970b03a7939a88 ib
  let out := dataPtr dst
  memcpy (out+10) (keyPtr m) 32
  memcpy (out+42) (keyPtr v) 32
  storeU8 out 74 vb
  storeU8 out 75 ab
  storeU64 out 84 1

@[noinline] def feesWrite (dst m : Ptr) (b : UInt8) : SolanaM Unit := do
  Create.init dst 0xdbdd449ca22fbbe7 b
  let out := dataPtr dst
  memcpy (out+10) (keyPtr m) 32
  storeU64 out 61 1

@[noinline] def settlement (dst domain m : Ptr) (b : UInt8) : SolanaM Unit := do
  Create.init dst 0x51b763cb3a2c481a b
  let out := dataPtr dst
  memcpy (out+10) (keyPtr domain) 32
  memcpy (out+42) (dataPtr m+42) 4

@[inline] def body (g cfg domain market mint auth vault ins fees pool token sys pid n : Ptr) : SolanaM Unit := do
  let vb ← vaultOpen g market mint auth vault token sys pid
  let ib ← insOpen g market ins sys pid
  let fb ← feeOpen g market fees sys pid
  let sb ← poolOpen g market pool sys pid
  parents g cfg domain market mint pid
  let ab ← authority market auth pid
  if n == 12 then
    insurance ins market vault ib vb ab
    feesWrite fees market fb
    settlement pool domain market sb
  else
    SolanaM.require (n <= 255) 6000
    extra sys (n-12).toUInt8.toUInt64

@[noinline] def parse (input pid n : Ptr) : SolanaM Unit := do
  let g := Input.firstAccount input
  let cfg ← nextCursor g
  let domain ← nextCursor cfg
  let market ← nextCursor domain
  let mint ← nextCursor market
  let auth ← nextCursor mint
  let vault ← nextCursor auth
  let ins ← nextCursor vault
  let fees ← nextCursor ins
  let pool ← nextCursor fees
  let token ← nextCursor pool
  let sys ← nextCursor token
  headers g cfg domain market mint auth vault ins fees pool token sys pid
  let resolved ← resolve auth cfg domain market mint
  body g cfg domain market mint resolved vault ins fees pool token sys pid n

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) n
  let len ← rawLoadU64 after
  SolanaM.require (len >= 8) Err.invalidInstructionData
  let tag ← rawLoadU64 (after+8)
  SolanaM.require (tag == 0x488daa5f40851cb9) Err.invalidInstructionData
  SolanaM.require (n >= 12) Err.notEnoughAccountKeys
  parse input (after+8+len) n

end Program.MarketReserves
