import CohortCloseReceiver
import CohortCloseFunds
import CohortCloseEmit

namespace Program.CohortClose
open LeanSVM Owner
open AccountView (keyPtr dataPtr nextCursor)
open CohortCloseSource (selected aliases live lookup history frozen capture)

/-- Store the original page search table and the source-consumption bit.
Receiver contributions use disjoint buffers starting at 240 and 328. -/
@[noinline] def setup (ctx pid first n index : Ptr) : SolanaM Unit := do
  storeU64 ctx 0 pid
  storeU64 ctx 24 n
  storeU64 ctx 32 (1 <<< index)
  storeU64 ctx 152 first
  storeU64 ctx 416 0
  storeU64 ctx 424 0

@[inline] def resolve (d m i mint a v l w pool j tok st risk ly ma ip ex c r g first pid ix n : Ptr) :
    SolanaM Unit := do
  aliases first n
  selected (dataPtr risk) (dataPtr ly) (dataPtr ex) ix
  let slot ← live (dataPtr st) (dataPtr risk) (dataPtr c)
  let index ← lookup pid first n (dataPtr m) ix
  let page ← inputAddr (dataPtr (← Input.skipAccounts first index)) 4393
  frozen page ix (dataPtr ex)
  history d m ip r g ix
  capture (dataPtr r) page (dataPtr ly) (dataPtr risk) slot
  CohortCloseTerms.commit (dataPtr r) (dataPtr g) (dataPtr i) (dataPtr pool)
  let prior ← loadU64 (dataPtr ip) 57
  let ctx ← stackAlloc 432
  setup ctx pid first n index
  let draft ← stackAlloc 96
  CohortCloseReceiver.take (dataPtr ip) (dataPtr r) (dataPtr risk) (dataPtr c) draft
  CohortCloseReceiver.edit ctx (dataPtr ip) (dataPtr ex) (dataPtr ly) draft
  CohortCloseFunds.settle m i mint a v (dataPtr l) w j tok (dataPtr risk) (dataPtr pool) page (dataPtr r)
  CohortCloseEmit.takeover r (dataPtr pool)
  CohortCloseReceiver.migrate ctx (dataPtr ly) (dataPtr ex)
  CohortCloseEmit.movement ctx (dataPtr ex)
  CohortCloseReceiver.finish (dataPtr ma) (dataPtr ip) (dataPtr ex) prior

@[noinline] def parse (input pid ix len n : Ptr) : SolanaM Unit := do
  let payer := Input.firstAccount input
  let d ← nextCursor payer
  let m ← nextCursor d
  let i ← nextCursor m
  let mint ← nextCursor i
  let a ← nextCursor mint
  let v ← nextCursor a
  let l ← nextCursor v
  let x ← nextCursor l
  let w ← nextCursor x
  let pool ← nextCursor w
  let j ← nextCursor pool
  let tok ← nextCursor j
  let st ← nextCursor tok
  let risk ← nextCursor st
  let ly ← nextCursor risk
  let ma ← nextCursor ly
  let ip ← nextCursor ma
  let ex ← nextCursor ip
  let c ← nextCursor ex
  let r ← nextCursor c
  let g ← nextCursor r
  let sys ← nextCursor g
  let first ← nextCursor sys
  CohortCloseAccounts.prepare payer d m i mint a v l x w pool j tok st risk ly ma ip ex c r g sys pid ix len
  resolve d m i mint a v l w pool j tok st risk ly ma ip ex c r g first pid ix n

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) count
  let len ← rawLoadU64 after
  SolanaM.require (len >= 8) Err.invalidInstructionData
  SolanaM.require ((← rawLoadU64 (after+8)) == 0xf1c4d223d6311d8a) Err.invalidInstructionData
  SolanaM.require (count >= 23) Err.notEnoughAccountKeys
  SolanaM.require (len >= 68) Err.invalidInstructionData
  parse input (after+8+len) (after+8) len (count-23)

end Program.CohortClose
