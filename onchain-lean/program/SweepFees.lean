import TopUpInsurance
import Activate

/-! Schema-7 local-unified fee sweep. Each counter belongs to one of
four shards. Classification preserves the fractional carry and only the
insurance share is paid out of the clearing vault. -/
namespace Program.SweepFees
open LeanSVM Owner
open AccountView (keyPtr dataPtr ownerPtr nextCursor)

@[noinline] def markers (d m i mint a v : Ptr) : SolanaM Unit := do
  requireNonDup d Err.illegalOwner
  requireNonDup m Err.invalidAccountData
  requireNonDup i 2040
  requireNonDup mint (if (← rawLoadU8 mint) == 2 then 2040 else Err.illegalOwner)
  requireNonDup a (if (← rawLoadU8 a) == 2 then 2040 else Err.invalidSeeds)
  requireNonDup v 2040

@[inline] def mutableIndex (k : UInt8) := k == 2 || k == 5 || k == 6 || k == 8 || k == 9

@[noinline] def remaining (l x w f tok : Ptr) : SolanaM Unit := do
  requireNonDup l 2040
  let marker ← rawLoadU8 x
  requireNonDup x (if marker == 2 || marker == 5 || marker == 6 then 2040 else Err.invalidSeeds)
  requireNonDup w 2040
  requireNonDup f 2040
  let k ← rawLoadU8 tok
  requireNonDup tok (if mutableIndex k then 2040 else 2007)

@[noinline] def lanes (l f pid : Ptr) : SolanaM Unit := do
  MarketReserves.record l pid 76 0x9b8205a5585c3a7f
  requireWritable l 2000
  MarketReserves.record f pid 69 0xdbdd449ca22fbbe7
  requireWritable f 2000

@[inline] def address (acc pid buf count out : Ptr) : SolanaM Unit := do
  SolanaM.require ((← createProgramAddress buf count pid out) == 0) Err.invalidSeeds
  requireKeyEq out (keyPtr acc) Err.invalidSeeds

@[noinline] def ledger (d l pid : Ptr) : SolanaM Unit := do
  let a := dataPtr l
  requireKeyEq (a+10) (keyPtr d) 2001
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU16 a 42) == 0) 6004
  let buf ← stackAlloc 104
  storeU32 buf 64 0x68736163
  seed buf 0 (buf+64) 4
  seed buf 16 (dataPtr d+10) 2
  seed buf 32 (a+42) 2
  seed buf 48 (a+9) 1
  address l pid buf 4 (buf+72)

@[noinline] def vault (d mint x w pid : Ptr) : SolanaM Unit := do
  requireKeyEq (dataPtr d+44) (keyPtr w) 6003
  let buf ← stackAlloc 128
  storeU64 buf 80 0x75615f746c756176
  storeU16 buf 88 0x6874
  storeU16 buf 90 0
  seed buf 0 (buf+80) 10
  seed buf 16 (dataPtr d+10) 2
  seed buf 32 (buf+90) 2
  seed buf 48 (dataPtr d+77) 1
  address x pid buf 4 (buf+96)
  seed buf 0 (buf+80) 5
  seed buf 48 (keyPtr mint) 32
  seed buf 64 (dataPtr d+76) 1
  address w pid buf 5 (buf+96)

@[noinline] def fees (m f pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 112
  storeU32 buf 64 0x656566
  storeU16 buf 76 0
  seed buf 0 (buf+64) 3
  seed buf 16 (dataPtr m+42) 4
  seed buf 32 (buf+76) 2
  seed buf 48 (dataPtr f+9) 1
  address f pid buf 4 (buf+80)
  requireKeyEq (dataPtr f+10) (keyPtr m) 2001
  SolanaM.require ((← loadU8 (dataPtr f) 8) == 7 && (← loadU16 (dataPtr f) 42) == 0) 6004

@[inline] def prepare (d m i mint a v l x w f tok pid : Ptr) : SolanaM Unit := do
  markers d m i mint a v
  remaining l x w f tok
  TopUpInsurance.records d m i pid
  TopUpInsurance.assets mint v w tok
  lanes l f pid
  TopUpInsurance.parents d m mint pid
  TopUpInsurance.reserve m i mint a v pid
  ledger d l pid
  vault d mint x w pid
  fees m f pid
  TopUpInsurance.accounts x mint a v w

@[noinline] def slot (p pid : Ptr) : SolanaM Unit := do
  let k ← rawLoadU8 p
  requireNonDup p (if mutableIndex k then 2040 else if k < 11 then 6013 else 6008)
  requireWritable p 6028
  requireKeyEq (ownerPtr p) pid 6004
  SolanaM.require (!(← AccountView.isExecutable p)) 6004
  SolanaM.require ((← AccountView.dataLen p) == 59) 6004
  SolanaM.require ((← loadU64 (dataPtr p) 0) == 0x1e6c9e98d01fc90f) 6004

@[noinline] def counters (m a b c d pid : Ptr) : SolanaM Unit := do
  slot a pid
  slot b pid
  slot c pid
  slot d pid
  let mask := (← Activate.counter m a pid) ||| (← Activate.counter m b pid) |||
    (← Activate.counter m c pid) ||| (← Activate.counter m d pid)
  SolanaM.require (mask == 15) 6013

@[inline] def add (x y : Ptr) : SolanaM Ptr := do
  SolanaM.require (y <= 0xffffffffffffffff-x) 6010
  return x+y

@[noinline] def pending (a b c d : Ptr) : SolanaM Ptr := do
  let u ← add (← loadU64 (dataPtr a) 43) (← loadU64 (dataPtr b) 43)
  let v ← add u (← loadU64 (dataPtr c) 43)
  add v (← loadU64 (dataPtr d) 43)

@[noinline] def total (l : Ptr) : SolanaM Ptr := do
  let active ← loadU64 l 44
  let fee ← loadU64 l 52
  let settled ← loadU64 l 60
  SolanaM.require (active <= Cash.cap && fee <= Cash.cap-active &&
    settled <= Cash.cap-active-fee) 6013
  return active+fee+settled

@[noinline] def classify (l f n : Ptr) : SolanaM Unit := do
  let old ← loadU8 f 60
  SolanaM.require (n <= Cash.cap && old < 4) 6010
  let ins := (n+old.toUInt64) / 4
  let _ ← add (← loadU64 f 52) ins
  let _ ← add (← loadU64 f 44) (n-ins)
  let _ ← total l
  SolanaM.require (n <= (← loadU64 l 44)) 6013

@[noinline] def folded (d m f n : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  let e := buf+16
  storeU64 buf 0 e
  storeU64 buf 8 71
  storeU64 e 0 0x0bc4284d0d8079ef
  storeU8 e 8 7
  memcpy (e+9) (dataPtr m+42) 4
  memcpy (e+13) (keyPtr d) 32
  storeU64 e 45 n
  let old ← loadU8 f 60
  storeU8 e 53 old
  let units := n+old.toUInt64
  let ins := if n == 0 then 0 else units / 4
  storeU8 e 54 (if n == 0 then old else (units % 4).toUInt8)
  storeU64 e 55 (n-ins)
  storeU64 e 63 ins
  sysLogData buf 1

@[noinline] def eligible (l f i v w n : Ptr) : SolanaM Ptr := do
  let old ← loadU8 f 60
  let ins := if n == 0 then 0 else (n+old.toUInt64) / 4
  let amount := (← loadU64 f 52)+ins
  SolanaM.require (amount > 0) 6009
  let allocated ← total l
  let funded ← loadU64 i 76
  SolanaM.require ((← loadU64 w 64) >= allocated && (← loadU64 v 64) >= funded &&
    old < 4) 6013
  SolanaM.require (amount <= (← loadU64 l 52)+n && funded <= Cash.cap &&
    amount <= Cash.cap-funded) 6013
  return amount

@[inline] def fold (d m l f i v w n : Ptr) : SolanaM Ptr := do
  if n != 0 then classify l f n
  folded d m f n
  eligible l f i v w n

@[noinline] def post (l f n amount : Ptr) : SolanaM Unit := do
  let units := n+(← loadU8 f 60).toUInt64
  storeU64 l 44 ((← loadU64 l 44)-n)
  storeU64 l 52 ((← loadU64 l 52)+n-amount)
  storeU64 f 44 ((← loadU64 f 44)+(n-units/4))
  storeU64 f 52 0
  storeU8 f 60 (units % 4).toUInt8
  bump l 68
  bump f 61

@[noinline] def clear (p : Ptr) : SolanaM Unit := do
  storeU64 (dataPtr p) 43 0
  storeU64 (dataPtr p) 51 0

@[noinline] def swept (d m f i v w n : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 184
  let e := buf+16
  storeU64 buf 0 e
  storeU64 buf 8 168
  storeU64 e 0 0xaccaaa4a8873da60
  storeU8 e 8 7
  memcpy (e+9) (keyPtr d) 32
  memcpy (e+41) (dataPtr m+42) 4
  memcpy (e+45) (f+42) 2
  storeU64 e 47 n
  memcpy (e+55) (keyPtr w) 32
  memcpy (e+87) (keyPtr v) 32
  storeU64 e 119 (← loadU64 i 76)
  storeU64 e 127 (← loadU64 f 44)
  storeU8 e 135 (← loadU8 f 60)
  storeU64 e 136 (← loadU64 (dataPtr w) 64)
  storeU64 e 144 (← loadU64 (dataPtr v) 64)
  storeU64 e 152 (← loadU64 f 61)
  storeU64 e 160 (← loadU64 i 84)
  sysLogData buf 1

@[inline] def pay (d i mint v x w tok amount : Ptr) : SolanaM Unit := do
  let before ← loadU64 (dataPtr v) 64
  let source ← loadU64 (dataPtr w) 64
  let funded ← loadU64 (dataPtr i) 76
  Cash.pay tok w mint v x amount (dataPtr d)
  SolanaM.require (amount <= 0xffffffffffffffff-before) 6013
  TopUpInsurance.credit i v w before source funded amount

@[inline] def applySweep (d m i mint v l x w f tok a b c z : Ptr) : SolanaM Unit := do
  let n ← pending a b c z
  let amount ← fold d m (dataPtr l) (dataPtr f) (dataPtr i) (dataPtr v) (dataPtr w) n
  pay d i mint v x w tok amount
  post (dataPtr l) (dataPtr f) n amount
  clear a
  clear b
  clear c
  clear z
  swept d m (dataPtr f) (dataPtr i) v w amount

@[noinline] def parse (input pid count : Ptr) : SolanaM Unit := do
  let d := Input.firstAccount input
  let m ← nextCursor d
  let i ← nextCursor m
  let mint ← nextCursor i
  let auth ← nextCursor mint
  let v ← nextCursor auth
  let l ← nextCursor v
  let x ← nextCursor l
  let w ← nextCursor x
  let f ← nextCursor w
  let tok ← nextCursor f
  prepare d m i mint auth v l x w f tok pid
  SolanaM.require (count <= 75) 6011
  SolanaM.require (count == 15) 6013
  let a ← nextCursor tok
  let b ← nextCursor a
  let c ← nextCursor b
  let z ← nextCursor c
  counters m a b c z pid
  applySweep d m i mint v l x w f tok a b c z

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) count
  let len ← rawLoadU64 after
  SolanaM.require (len >= 8) Err.invalidInstructionData
  SolanaM.require ((← rawLoadU64 (after+8)) == 0x942242764762e1af) Err.invalidInstructionData
  SolanaM.require (count >= 11) Err.notEnoughAccountKeys
  parse input (after+8+len) count

end Program.SweepFees
