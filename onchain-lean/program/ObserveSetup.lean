import ObserveWire

/-! Account creation precedes setup argument decoding. Successful
creation calls remain visible in a refused transaction's attempted
trace. All writes are provisional until the transaction commits. -/
namespace Program.ObserveSetup
open LeanSVM

@[noinline] def extra (sys : Ptr) (funded : Bool) : SolanaM Unit := do
  let first ← AccountView.nextCursor sys
  let marker ← rawLoadU8 first
  SolanaM.require (!(marker == 0 || marker == 5 || (funded && (marker == 6 || marker == 7)))) 2040
  SolanaM.fail 6000

@[noinline] def risk (input count msg len pid : Ptr) : SolanaM Unit := do
  let (g,p,d,m,st,a,sys,_,_) ← Input.parse7 input
  Govern.authority g p d pid
  Observe.market d m st pid 6004
  let cap ← if len >= 10 then loadU16 msg 8 else pure 0
  let bump ← Observe.openRisk g d m a sys pid
  SolanaM.require (len >= 10) Err.invalidInstructionData
  if count == 7 then
    Observe.saveRisk d m st a cap bump
  else
    extra sys false

/-- Reading the tuple is side-effect free. Defer its error until the
declared records have been processed, including both System calls. -/
@[inline] def terms (msg len : Ptr) : SolanaM (Bool × Ptr) := do
  if len >= 33 then
    let fast ← loadU8 msg 8
    let n := (← loadU32 msg 29).toUInt64
    return (fast <= 1 && len >= 33+4*n,n)
  else return (false,0)

@[noinline] def funding (input count msg len pid : Ptr) : SolanaM Unit := do
  let (g,p,d,m,st,a,f,x,sys,_,_) ← Input.parse9 input
  let (fits,n) ← terms msg len
  Govern.authority g p d pid
  Observe.market d m st pid 6007
  Observe.createFund g m f sys pid false
  Observe.createFund g m x sys pid true
  Govern.risk d m a pid
  SolanaM.require fits Err.invalidInstructionData
  if count == 9 then
    Observe.initializeTerms (AccountView.dataPtr st) (AccountView.dataPtr a) (AccountView.dataPtr f) msg n
  else
    extra sys true

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) n
  let len ← rawLoadU64 after
  SolanaM.require (len >= 8) Err.invalidInstructionData
  let msg := after+8
  let tag ← rawLoadU64 msg
  if tag == 0xec7b641c75a80439 then
    risk input n msg len (msg+len)
  else if tag == 0xe82dfe6548ec11f2 then
    funding input n msg len (msg+len)
  else
    ObserveWire.entry input

end Program.ObserveSetup
