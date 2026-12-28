import FundBuffer
import Collect
import Venue.Cross

namespace Program.CollectLog
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents EventBuffer FundBuffer

/-! Keep the byte slices as they occur in the source. In particular
the trading and funding limbs precede the old checkpoint in the log. -/
abbrev tag : Ptr := 0xe5da2a0dbb184db0

def payload (slot pool row : Bytes) (account : Key) (atoms : Ptr) :=
  encode 8 tag.toNat ++ [7] ++ (pool.drop 10).take 32 ++ slot.take 4 ++
  asBytes account ++ (pool.drop 80).take 8 ++ encode 8 atoms.toNat ++
  (slot.drop 4).take 24 ++ (slot.drop 44).take 32 ++ (slot.drop 28).take 16 ++
  row.take 16 ++ (row.drop 48).take 32 ++ (pool.drop 48).take 32

def emit (b ctx slot pool row atoms : Ptr) : SolanaM Unit := do
  let e := b+16
  memcpy (e+9) (pool+10) 32
  (do storeU32 e 41 (← loadU32 slot 0))
  (do memcpy (e+45) (← loadU64 ctx 16) 32)
  (do storeU64 e 77 (← loadU64 pool 80))
  storeU64 e 85 atoms
  memcpy (e+93) (slot+4) 24
  memcpy (e+117) (slot+44) 32
  memcpy (e+149) (slot+28) 16
  memcpy (e+165) row 16
  memcpy (e+181) (row+48) 32
  memcpy (e+213) (pool+48) 32
  sysLogData b 1

theorem parts (ctx slot pool row atoms : Ptr) :
    Collect.collectionEvent ctx slot pool row atoms =
      (header 264 245 tag >>= fun b => emit b ctx slot pool row atoms) := by
  simp only [Collect.collectionEvent,header,emit,Owner.seed,GovernRole.assoc,
    CreateInvoke.pureBind,tag,UInt64.zero_add]

structure Inputs (s : SvmState) (ctx slot pool row : Ptr)
    (xs ys zs : Bytes) (k : Key) : Prop where
  position : Source s slot xs
  shard : Source s pool ys
  prepared : Source s row zs
  owner : Source s (s.readU64 (ctx+16)) (asBytes k)
  context : s.stackSp.toNat ≤ (ctx+16).toNat
  fits : (ctx+16).toNat+8 ≤ 2^64
  sizeSlot : 76 ≤ xs.length
  sizePool : 88 ≤ ys.length
  sizeRow : 80 ≤ zs.length
  room : 264 ≤ s.stackSp.toNat

variable {s t : SvmState} {ctx p r b a : Ptr} {xs ys zs : Bytes} {k : Key}

theorem owner (h : Source s (s.readU64 (ctx+16)) (asBytes k))
    (ge : s.stackSp.toNat ≤ (ctx+16).toNat) (fit : (ctx+16).toNat+8 ≤ 2^64)
    (pre : Prefix 264 s t b xs 45) :
    ∃ u, (do memcpy (b+16+45) (← loadU64 ctx 16) 32) t = .ok () u ∧
      Prefix 264 s u b (xs ++ asBytes k) 77 := by
  obtain ⟨u,ok,out⟩ := pre.copy h 32 (by simp [asBytes,width])
  refine ⟨u,?_,out⟩
  simp only [Bind.bind,SolanaM.bind,loadU64,rawLoadU64,original pre.frame _ ge fit]
  exact ok

theorem amount (pre : Prefix 264 s t b xs 85) (atoms : Ptr) :
    ∃ u, storeU64 (b+16) 85 atoms t = .ok () u ∧
      Prefix 264 s u b (xs ++ encode 8 atoms.toNat) 93 :=
  ⟨_,rfl,wide pre.frame _ _ pre.atEnd (by rw [pre.length];decide),
    by rw [List.length_append,width,pre.length]⟩

end Program.CollectLog
