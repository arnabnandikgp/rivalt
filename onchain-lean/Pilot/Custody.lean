import LeanSVM.CPI
import Pilot.Terms

/-! Test-only schema-7 adapter for a fixed bank, with externally prepared PDAs and
risk snapshots. This file is not a replacement for the Anchor account validator.
A slot is flat or long one lot at a 100-atom basis and mark, with one atom due.
Zero funding, 10% initial margin and an empty settlement shard per slot. -/
namespace Pilot.Custody
open LeanSVM LeanSVM.CPI

@[inline] def check (b : Bool) : SolanaM Unit := SolanaM.require b Err.invalidAccountData

@[noinline] def record (acc : AccountView) (pid : Ptr) (size tag : UInt64) : SolanaM Ptr := do
  AccountView.requireNonDup acc
  check (← pubkeyEq (AccountView.ownerPtr acc) pid)
  check ((← AccountView.dataLen acc) == size)
  let p := AccountView.dataPtr acc
  check ((← loadU64 p 0) == tag && (← loadU8 p 8) == 7)
  return p

@[noinline] def settle (cursor slot pid domain : Ptr) (id : UInt64) : SolanaM Unit := do
  check ((← loadU32 slot 0).toUInt64 == id)
  let state ← record cursor pid 51 0xc2a4605fd77b7d00
  let second := cursor + ABI.accFixedStride + 56
  check (second == (← AccountView.nextCursor cursor))
  let risk ← record second pid 243 0x0daa795200b17e82
  let third := second + ABI.accFixedStride + 248
  check (third == (← AccountView.nextCursor second))
  let _ ← record third pid 88 0x51b763cb3a2c481a
  let pool := AccountView.dataPtr third
  check (← pubkeyEq (state + 10) (risk + 43))
  check (← pubkeyEq (risk + 11) domain)
  check ((← loadU32 risk 75).toUInt64 == id && (← loadU8 risk 10) == 1)
  check ((← loadU64 state 42) == (← loadU64 risk 169))
  SolanaM.require ((← loadU64 risk 119) == 10000 && (← loadU64 risk 127) == 10000) 6018
  check ((← loadU64 risk 135) == 100000000 && (← loadU64 risk 143) == 0)
  check ((← loadU16 risk 177) == 1000 && (← loadU16 risk 179) == 500)
  check ((← loadU64 risk 181) == 0 && (← loadU64 risk 189) == 0)
  check ((← loadU64 risk 205) > 10000 && (← loadU8 risk 213) == 0)
  check ((← loadU64 risk 214) > 0 && (← loadU64 risk 230) > 0)
  check (← pubkeyEq (pool + 10) domain)
  check ((← loadU32 pool 42).toUInt64 == id && (← loadU16 pool 46) == 0)
  check ((← loadU64 pool 48) == 0 && (← loadU64 pool 56) == 0)
  check ((← loadU64 pool 64) == 0 && (← loadU64 pool 72) == 0)
  let q ← loadU64 slot 4
  check (q <= 1 && (← loadU64 slot 12) == q * 100000000000000 && (← loadU64 slot 20) == 0)
  check ((← loadU64 slot 28) == 0 && (← loadU64 slot 36) == 0)
  -- Signed i128 in little-endian subatoms, exactly -10^12.
  check ((← loadU64 slot 44) == 0xffffff172b5af000 && (← loadU64 slot 52) == 0xffffffffffffffff)
  check ((← loadU64 slot 60) == 0 && (← loadU64 slot 68) == 0)
  check ((← loadU64 slot 84) == 0 && (← loadU32 slot 92) == 0)
  storeU64 slot 44 0
  storeU64 slot 52 0
  storeU64 pool 48 1000000000000
  storeU64 pool 80 (← checkedAdd64 (← loadU64 pool 80) 1)

-- Sizes include the serialized account header and the aligned payload.
-- The bank fixture has empty system signer and authority accounts and a
-- 36-byte upgradeable token program. Reject another layout before walking.
abbrev portfolioStart : UInt64 :=
  8 + 9 * ABI.accFixedStride + 88 + 1704 + 80 + 88 + 168 + 168 + 40
abbrev marketStride : UInt64 := 3 * ABI.accFixedStride + 56 + 248 + 88

@[noinline] def four (ctx cursor slot : Ptr) (count id : UInt64) : SolanaM Unit := do
  if count <= id then return ()
  settle cursor slot (← loadU64 ctx 0) (← loadU64 ctx 8) id
  storeU64 ctx 40 ((← loadU64 ctx 40) + (← loadU64 slot 4) * 10)
  if count <= id + 1 then return ()
  settle (cursor + marketStride) (slot + 96) (← loadU64 ctx 0) (← loadU64 ctx 8) (id + 1)
  storeU64 ctx 40 ((← loadU64 ctx 40) + (← loadU64 slot 100) * 10)
  if count <= id + 2 then return ()
  settle (cursor + 2 * marketStride) (slot + 192) (← loadU64 ctx 0) (← loadU64 ctx 8) (id + 2)
  storeU64 ctx 40 ((← loadU64 ctx 40) + (← loadU64 slot 196) * 10)
  if count <= id + 3 then return ()
  settle (cursor + 3 * marketStride) (slot + 288) (← loadU64 ctx 0) (← loadU64 ctx 8) (id + 3)
  storeU64 ctx 40 ((← loadU64 ctx 40) + (← loadU64 slot 292) * 10)

@[noinline] def collect (ctx cursor slot : Ptr) (count : UInt64) : SolanaM UInt64 := do
  four ctx cursor slot count 0
  four ctx (cursor + 4 * marketStride) (slot + 384) count 4
  four ctx (cursor + 8 * marketStride) (slot + 768) count 8
  four ctx (cursor + 12 * marketStride) (slot + 1152) count 12
  loadU64 ctx 40

/-- Build classic Token TransferChecked with Rivalt's unchanged authority seeds. -/
@[noinline] def pay (token vault mint wallet : AccountView) (ctx : Ptr) : SolanaM Unit := do
  let auth ← loadU64 ctx 16
  let domain ← loadU64 ctx 24
  let amount ← loadU64 ctx 32
  let buf ← stackAlloc 440
  let metas := buf + 40
  let infos := buf + 104
  let instruction := buf + 328
  let tag := buf + 344
  storeU64 tag 0 0x75615f746c756176
  storeU16 tag 8 0x6874
  storeU16 tag 10 0
  let seeds ← writePdaSignerSeeds4 (buf + 360) tag 10 (domain + 10) 2 (tag + 10) 2 (domain + 77) 1
  storeU8 instruction 0 12
  storeU64 instruction 1 amount
  storeU8 instruction 9 6
  writeMeta metas vault 1 0
  writeMeta (metas + 16) mint 0 0
  writeMeta (metas + 32) wallet 1 0
  writeMeta (metas + 48) auth 0 1
  writeAccountInfo infos vault
  writeAccountInfo (infos + 56) mint
  writeAccountInfo (infos + 112) wallet
  writeAccountInfo (infos + 168) auth
  writeInstruction buf (AccountView.keyPtr token) metas 4 instruction 10
  let status ← sysInvokeSignedC buf infos 4 seeds 1
  SolanaM.require (status == 0) status

@[noinline] def classic (token mint vault wallet : AccountView) : SolanaM Unit := do
  let k := AccountView.keyPtr token
  check ((← loadU64 k 0) == 0x93a165d7e1f6dd06 && (← loadU64 k 8) == 0xac79ebce46e1cbd9)
  check ((← loadU64 k 16) == 0x91375b5fed85b41c && (← loadU64 k 24) == 0xa900ff7e85f58c3a)
  check (← AccountView.isExecutable token)
  check ((← AccountView.dataLen mint) == 82 && (← AccountView.dataLen vault) == 165 &&
    (← AccountView.dataLen wallet) == 165)
  check (← pubkeyEq (AccountView.ownerPtr mint) k)
  check (← pubkeyEq (AccountView.ownerPtr vault) k)
  check (← pubkeyEq (AccountView.ownerPtr wallet) k)
  check (← pubkeyEq (AccountView.dataPtr vault) (AccountView.keyPtr mint))
  check (← pubkeyEq (AccountView.dataPtr wallet) (AccountView.keyPtr mint))

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  check (n >= 9 && n <= 57)
  let (owner, domain, margin, ledger, mint, auth, vault, wallet, token, ix, pid) ← Input.parse9 input
  AccountView.requireNonDup owner
  AccountView.requireNonDup mint
  AccountView.requireNonDup auth
  AccountView.requireNonDup vault
  AccountView.requireNonDup wallet
  AccountView.requireNonDup token
  check (← AccountView.isSigner owner)
  check (ix.len == 16)
  let ctx ← stackAlloc 80
  check ((← getClock (ctx + 40)) == 0)
  check ((← loadU64 ctx 40) == 10000 && (← loadU64 ctx 72) == 10000)
  let d ← record domain pid 82 0x1b7329923fe7bfa7
  let m ← record margin pid 1698 0x30a1c450c38e1198
  let l ← record ledger pid 76 0x9b8205a5585c3a7f
  let dk := AccountView.keyPtr domain
  check (← pubkeyEq (d + 12) (AccountView.keyPtr mint))
  check (← pubkeyEq (d + 44) (AccountView.keyPtr vault))
  check (← pubkeyEq (m + 10) dk)
  check (← pubkeyEq (m + 42) (AccountView.keyPtr owner))
  check (← pubkeyEq (l + 10) dk)
  check ((← loadU16 l 42) == 0 && (← loadU8 m 82) == 0)
  classic token mint vault wallet
  let v := AccountView.dataPtr vault
  let w := AccountView.dataPtr wallet
  check (← pubkeyEq (v + 32) (AccountView.keyPtr auth))
  check (← pubkeyEq (w + 32) (AccountView.keyPtr owner))
  let withdraw := (← loadU64 ix.ptr 0) == 0x22a16d949c4612b7
  check (withdraw || (← loadU64 ix.ptr 0) == 0xb6f2e15289c623f2)
  let amount ← loadU64 ix.ptr 8
  check (amount > 0 && amount <= cap)
  let cash ← loadU64 m 83
  let active ← loadU64 l 44
  let settlement ← loadU64 l 60
  let physical ← loadU64 v 64
  let before ← checkedAdd64 active (← checkedAdd64 settlement (← loadU64 l 52))
  check (cash <= active && before <= cap && before <= physical)
  let slots := (← loadU32 m 150).toUInt64
  check (slots <= 16)
  if withdraw then
    SolanaM.require ((← loadU64 m (154 + slots * 96)) == 0) 6042
    SolanaM.require (n == 9 + slots * 3) 6027
    check ((← loadU8 m 78) == 1 && (← loadU8 m 79) == 0)
    storeU64 ctx 0 pid
    storeU64 ctx 8 dk
    storeU64 ctx 16 auth
    storeU64 ctx 24 d
    storeU64 ctx 32 amount
    storeU64 ctx 40 0
    let start := input + portfolioStart
    check (start == (← AccountView.nextCursor token))
    let initial ← collect ctx start (m + 154) slots
    let held ← checkedAdd64 (← loadU64 m 91) initial
    SolanaM.require (permits cash held slots amount) 6012
    pay token vault mint wallet ctx
    check ((← loadU64 v 64) == physical - amount)
    storeU64 l 60 (settlement + slots)
    storeU64 m 83 (cash - slots - amount)
    storeU64 l 44 (active - slots - amount)
  else
    check (n == 9 && before + amount <= cap)
    let expected ← checkedAdd64 physical amount
    tokenTransferChecked token wallet mint vault owner amount 6
    check ((← loadU64 v 64) == expected)
    storeU64 m 83 (cash + amount)
    storeU64 l 44 (active + amount)
  let ms ← loadU64 m 101
  let ls ← loadU64 l 68
  SolanaM.require (ms != 0xffffffffffffffff && ls != 0xffffffffffffffff) 6010
  storeU64 m 101 (ms + 1)
  storeU64 l 68 (ls + 1)

end Pilot.Custody
