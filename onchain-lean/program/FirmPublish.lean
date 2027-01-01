import FirmInstall

namespace Program.FirmPublish
open LeanSVM Owner

@[inline] def header (acc pid size tag : Ptr) : SolanaM Unit := do
  requireNonDup acc 2040
  requireKeyEq (AccountView.ownerPtr acc) pid Err.illegalOwner
  check ((← AccountView.dataLen acc) == size)
  check ((← loadU64 (AccountView.dataPtr acc) 0) == tag)

@[noinline] def registration (owner reg pid : Ptr) : SolanaM Unit := do
  let r := AccountView.dataPtr reg
  let buf ← stackAlloc 88
  storeU64 buf 48 0x72656b616d
  seed buf 0 (buf+48) 5
  seed buf 16 (r+10) 4
  seed buf 32 (r+9) 1
  SolanaM.require ((← createProgramAddress buf 3 pid (buf+56)) == 0) Err.invalidSeeds
  requireKeyEq (buf+56) (AccountView.keyPtr reg) Err.invalidSeeds
  requireKeyEq (r+46) (AccountView.keyPtr owner) 2001
  SolanaM.require ((← loadU8 r 8) == 7 && (← loadU8 r 214) == 1) 6014

@[noinline] def lane (reg account pid : Ptr) : SolanaM Unit := do
  let a := AccountView.dataPtr account
  let buf ← stackAlloc 128
  storeU64 buf 80 0x61635f72656b616d
  storeU64 buf 88 0x70
  seed buf 0 (buf+80) 9
  seed buf 16 (AccountView.dataPtr reg+10) 4
  seed buf 32 (a+42) 4
  seed buf 48 (buf+89) 2
  seed buf 64 (a+9) 1
  SolanaM.require ((← createProgramAddress buf 5 pid (buf+96)) == 0) Err.invalidSeeds
  requireKeyEq (buf+96) (AccountView.keyPtr account) Err.invalidSeeds
  requireKeyEq (a+10) (AccountView.keyPtr reg) 2001
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU8 a 190) == 1) 6014

@[inline] def headers (reg cap pid : Ptr) : SolanaM Unit := do
  header reg pid 215 0x420dd5c7976ac4e7
  header cap pid 191 0x70a4844a5eb5c000

def prepare (owner reg cap book pid : Ptr) : SolanaM Unit := do
  requireSigner owner
  headers reg cap pid
  registration owner reg pid
  lane reg cap pid
  FirmChange.publication book pid
  let b := AccountView.dataPtr book
  requireKeyEq (b+10) (AccountView.keyPtr cap) 2001
  requireKeyEq (b+42) (AccountView.keyPtr owner) 2001

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let (owner,reg,cap,book,ix,pid) ← Input.parse4 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  check ((← loadU64 ix.ptr 0) == 0x79b3081d28354bb4)
  prepare owner reg cap book pid
  SolanaM.require (ix.len >= 16) Err.invalidInstructionData
  SolanaM.require (count == 4) 6000
  FirmInstall.replace (AccountView.dataPtr book) (ix.ptr+16) (ix.len-16)
    (← loadU64 ix.ptr 8) (← loadU64 (AccountView.dataPtr cap) 158)

end Program.FirmPublish
