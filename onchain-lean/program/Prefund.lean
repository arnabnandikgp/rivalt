import ProducerEnroll

/-! Anchor 2.0.0-rc.2 creates a prefunded PDA by topping up rent if
needed, allocating and assigning. The caller validates the System
account and prepares the same signer group as Create.invoke. -/
namespace Program.Prefund
open LeanSVM

@[inline] def transferBuffer (payer dst sys amount : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 200
  let metas := buf+40
  let infos := buf+72
  let payload := buf+184
  storeU32 payload 0 2
  storeU64 payload 4 amount
  CPI.writeMeta metas payer 1 1
  CPI.writeMeta (metas+16) dst 1 0
  CPI.writeAccountInfo infos payer
  CPI.writeAccountInfo (infos+56) dst
  CPI.writeInstruction buf (AccountView.keyPtr sys) metas 2 payload 12
  return buf

@[inline] def allocateBuffer (dst sys space : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 128
  let metas := buf+40
  let info := buf+56
  let payload := buf+112
  storeU32 payload 0 8
  storeU64 payload 4 space
  CPI.writeMeta metas dst 1 1
  CPI.writeAccountInfo info dst
  CPI.writeInstruction buf (AccountView.keyPtr sys) metas 1 payload 12
  return buf

@[inline] def assignBuffer (dst sys pid : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 152
  let metas := buf+40
  let info := buf+56
  let payload := buf+112
  storeU32 payload 0 1
  memcpy (payload+4) pid 32
  CPI.writeMeta metas dst 1 1
  CPI.writeAccountInfo info dst
  CPI.writeInstruction buf (AccountView.keyPtr sys) metas 1 payload 36
  return buf

@[noinline] def transfer (payer dst sys amount : Ptr) : SolanaM Unit := do
  let buf ← transferBuffer payer dst sys amount
  let rc ← sysInvokeSignedC buf (buf+72) 2 0 0
  SolanaM.require (rc == 0) rc

@[noinline] def allocate (dst sys space seeds : Ptr) : SolanaM Unit := do
  let buf ← allocateBuffer dst sys space
  let rc ← sysInvokeSignedC buf (buf+56) 1 (seeds+96) 1
  SolanaM.require (rc == 0) rc

@[noinline] def assign (dst sys pid seeds : Ptr) : SolanaM Unit := do
  let buf ← assignBuffer dst sys pid
  let rc ← sysInvokeSignedC buf (buf+56) 1 (seeds+96) 1
  SolanaM.require (rc == 0) rc

@[inline] def topUp (payer dst sys required current : Ptr) : SolanaM Unit := do
  if current < required then
    transfer payer dst sys (required-current)
  else
    return ()

@[noinline] def invoke (payer dst sys pid space seeds current : Ptr) : SolanaM Unit := do
  let required ← Create.rent space
  topUp payer dst sys required current
  allocate dst sys space seeds
  assign dst sys pid seeds
  Owner.check ((← AccountView.dataLen dst) == space)
  requireKeyEq (AccountView.ownerPtr dst) pid

end Program.Prefund
