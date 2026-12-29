import Fund

/-! The signed selector determines the account tuple. Keep the original
instruction length when finding the program ID, even with trailing data. -/
namespace Program.FundWire
open LeanSVM Owner

@[noinline] def extra (x : Ptr) (sample : Bool) : SolanaM Unit := do
  let first ← AccountView.nextCursor x
  let i ← rawLoadU8 first
  let dup := if sample then i == 7 else i == 2 || i == 3 || i == 4
  SolanaM.require (!dup) 2040
  SolanaM.fail 6000

@[noinline] def report (input n msg pid : Ptr) : SolanaM Unit := do
  let (r,d,m,st,b,a,f,x,_,_) ← Input.parse8 input
  Create.domainRecord d pid
  Observe.market d m st pid 6004
  Fund.snapshot d m a pid
  Fund.accounts m f x pid
  if n == 8 then
    let clock ← stackAlloc 40
    check ((← getClock clock) == 0)
    Fund.reporter r d m b pid clock
    let md := AccountView.dataPtr m
    let ad := AccountView.dataPtr a
    let fd := AccountView.dataPtr f
    let xd := AccountView.dataPtr x
    Fund.report md (AccountView.dataPtr st) ad fd xd msg clock
    Fund.sample r md ad fd xd msg clock
  else
    extra x true

@[noinline] def finalize (input n msg pid : Ptr) : SolanaM Unit := do
  let (d,m,a,f,x,_,_) ← Input.parse5 input
  Create.domainRecord d pid
  Create.marketRecord m pid
  requireKeyEq (AccountView.dataPtr m+10) (AccountView.keyPtr d)
  Fund.snapshot d m a pid
  Fund.accounts m f x pid
  requireWritable a
  requireWritable f
  if n == 5 then
    Fund.finish (AccountView.dataPtr m) (AccountView.dataPtr a) (AccountView.dataPtr f)
      (AccountView.dataPtr x) (← loadU64 msg 8)
  else
    extra x false

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) n
  let len ← rawLoadU64 after
  SolanaM.require (len >= 8) Err.invalidInstructionData
  let msg := after+8
  let tag ← rawLoadU64 msg
  if tag == 0x2d4b651970b192c8 then
    SolanaM.require (n >= 8) Err.notEnoughAccountKeys
    SolanaM.require (len >= 168) Err.invalidInstructionData
    report input n msg (msg+len)
  else
    SolanaM.require (tag == 0x5a95e03abfb85181) Err.invalidInstructionData
    SolanaM.require (n >= 5) Err.notEnoughAccountKeys
    SolanaM.require (len >= 16) Err.invalidInstructionData
    finalize input n msg (msg+len)

end Program.FundWire
