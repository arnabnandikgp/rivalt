import LaneCashFree

namespace Program.LaneCashJournal
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideMemory (value Fits Apart Stored)
open LaneCashBacking (Allocation space)
open LaneCashDebt (charge dust)
open LaneEndCredit (limit total)
variable {s t u v z : SvmState} {ctx ip l pool seq : Ptr}
    {a : Allocation} {d f : Nat}

def finish (l pool : Ptr) : SolanaM Ptr := do
  Owner.bump l 68
  return ← loadU64 pool 80

def book (ctx l pool : Ptr) : SolanaM Ptr := do
  let atoms ← loadU64 ctx 144
  CollectLedger.move l atoms
  CollectPost.post pool (ctx+160)
  finish l pool

def locate (ctx ip : Ptr) : SolanaM Ptr := do
  let l ← LaneCashPool.ledger ctx
  let pool ← Collect.shard ctx (ip+53)
  book ctx l pool

theorem split (ctx ip : Ptr) :
    LaneCashPool.post ctx ip = (do
      if ← Wide.zero (ctx+208) then return 0
      locate ctx ip : SolanaM Ptr) := by
  simp only [LaneCashPool.post,locate,book,CollectLedger.move,CollectPost.post,
    CollectPool.add,CollectPool.check,finish,UInt64.add_assoc,show (160:Ptr)+48 = 208 by decide,
    show (160:Ptr)+64 = 224 by decide,GovernRole.assoc]

theorem zero (empty : value s (ctx+208) = 0) (ip : Ptr) :
    LaneCashPool.post ctx ip s = .ok 0 s := by
  rw [split,CollectSequence.bind (WideOperation.zero s _),decide_eq_true empty,ite_eq_left rfl]
  rfl

theorem positive (more : value s (ctx+208) ≠ 0) (ip : Ptr) :
    LaneCashPool.post ctx ip s = locate ctx ip s := by
  rw [split,CollectSequence.bind (WideOperation.zero s _),decide_eq_false more,ite_eq_right (by decide)]

structure Layout (ctx l pool : Ptr) : Prop where
  ledger : ctx.toNat+472 ≤ l.toNat
  shard : ctx.toNat+472 ≤ pool.toNat
  last : l.toNat+76 ≤ 2^64
  endPool : pool.toNat+88 ≤ 2^64
  separate : l.toNat+76 ≤ pool.toNat ∨ pool.toNat+88 ≤ l.toNat

structure Reads (s : SvmState) (ctx l pool : Ptr) (a : Allocation) (d f : Nat) : Prop where
  active : (s.readU64 (l+44)).toNat = a.ledger.active
  fees : (s.readU64 (l+52)).toNat = a.ledger.fees
  allocated : (s.readU64 (l+60)).toNat = a.ledger.settlement
  counter : (s.readU64 (l+68)).toNat = a.ledger.sequence
  principal : value s (pool+48) = a.pool
  extra : value s (pool+64) = a.surplus
  revision : (s.readU64 (pool+80)).toNat = a.sequence
  debit : (s.readU64 (ctx+144)).toNat = charge d f
  principalIn : value s (ctx+208) = d
  extraIn : value s (ctx+224) = dust d f

theorem room (h : Layout ctx l pool) : CollectPool.Room pool (ctx+160) := by
  obtain ⟨_,_,_,_,_⟩ := h
  have a : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k:=160) (by omega)
  exact ⟨by omega,by omega⟩

end Program.LaneCashJournal
