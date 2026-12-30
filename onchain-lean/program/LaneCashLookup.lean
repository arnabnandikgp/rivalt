import LaneCashDistribution

namespace Program.LaneCashLookup
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput CollectTable CollectView
open AccountView (dataPtr keyPtr)
open Governance (Env)
variable {s t u : SvmState} {ctx q acc pid domain : Ptr} {xs : List Raw} {used : List Key}
  {k dom : Key} {x : Raw} {e : Env}

open CollectLookup (mark)

def select (ctx key : Ptr) : SolanaM Ptr := do
  let n ← loadU64 ctx 24
  let start ← loadU64 ctx 152
  let left ← Collect.seek start key n
  SolanaM.require (left > 0 && left <= n) 6013
  let i := n-left
  storeU64 ctx 32 ((← loadU64 ctx 32) ||| (1 <<< i))
  let acc ← Input.skipAccounts start i
  inputAddr acc 164

def inspect (pid domain acc : Ptr) : SolanaM Ptr := do
  requireWritable acc 6028
  Govern.record acc pid 76 0x9b8205a5585c3a7f 6013
  let l := dataPtr acc
  requireKeyEq (l+10) (keyPtr domain) 6013
  SolanaM.require ((← loadU16 l 42) == 0) 6013
  return l

def find (ctx domain : Ptr) : SolanaM Ptr := do
  let b ← stackAlloc 96
  storeU64 b 48 0x68736163
  Owner.seed b 0 (b+48) 4
  Owner.seed b 16 (dataPtr domain+10) 2
  Owner.seed b 32 (b+52) 2
  let pid ← loadU64 ctx 0
  Owner.check ((← tryFindProgramAddress b 3 pid (b+56) (b+88)) == 0)
  let acc ← select ctx (b+56)
  inspect pid domain acc

theorem tail (ctx buf domain pid : Ptr) : (do
  let n ← loadU64 ctx 24
  let start ← loadU64 ctx 152
  let left ← Collect.seek start (buf+56) n
  SolanaM.require (left > 0 && left <= n) 6013
  let i := n-left
  storeU64 ctx 32 ((← loadU64 ctx 32) ||| (1 <<< i))
  let acc ← inputAddr (← Input.skipAccounts start i) 164
  requireWritable acc 6028
  Govern.record acc pid 76 0x9b8205a5585c3a7f 6013
  let l := AccountView.dataPtr acc
  requireKeyEq (l+10) (AccountView.keyPtr domain) 6013
  SolanaM.require ((← loadU16 l 42) == 0) 6013
  return l : SolanaM Ptr) =
    (do let acc ← select ctx (buf+56);inspect pid domain acc : SolanaM Ptr) := by
  simp only [select,GovernRole.assoc]
  <;> rfl

theorem split (ctx : Ptr) :
    LaneCashPool.ledger ctx = (do let d ← loadU64 ctx 8; find ctx d : SolanaM Ptr) := by
  simp only [LaneCashPool.ledger,tail]
  <;> rfl

theorem selected {p n left : Ptr} (seek : Collect.seek p q n t = .ok left t)
    (size : t.readU64 (ctx+24) = n) (cursor : t.readU64 (ctx+152) = p)
    (bound : left.toNat ≤ n.toNat) :
    select ctx q t = if left = 0 then .err 6013 t else
      (Input.skipAccounts p (n-left) >>= fun acc => inputAddr acc 164) (mark t ctx (n-left)) := by
  have le : left ≤ n := UInt64.le_iff_toNat_le.mpr bound
  have read (p : Ptr) : loadU64 ctx p t = .ok (t.readU64 (ctx+p)) t := rfl
  rw [select,CollectSequence.bind (read 24),CollectSequence.bind (read 152),size,cursor,
    CollectSequence.bind seek]
  by_cases h : left = 0
  · rw [ite_eq_left h,h];rfl
  · have pos : 0 < left := UInt64.lt_iff_toNat_lt.mpr
      (by rw [← UInt64.toNat_inj,UInt64.toNat_zero] at h;rw [UInt64.toNat_zero];omega)
    have pass : SolanaM.require (left > 0 && left <= n) 6013 t = .ok () t :=
      (require_ok_iff ..).mpr ⟨by simp only [Bool.and_eq_true,decide_eq_true_eq];exact ⟨pos,le⟩,rfl⟩
    have write : storeU64 ctx 32 (t.readU64 (ctx+32) ||| (1 <<< (n-left))) t =
        .ok () (mark t ctx (n-left)) := rfl
    rw [ite_eq_right h,CollectSequence.bind pass,CollectSequence.bind (read 32),
      CollectSequence.bind write]

end Program.LaneCashLookup
