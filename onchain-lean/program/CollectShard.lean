import CollectSequence
import CashVaultBuffer

namespace Program.CollectShard
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput CollectTable CollectView CollectVisit OwnerScratch

/-! Construct the settlement address call in the original 64-byte
frame. The domain and market binding is checked after lookup. -/
def begin (slot : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 64
  storeU64 buf 48 0x656c74746573
  storeU16 buf 56 0
  Owner.seed buf 0 (buf+48) 6
  Owner.seed buf 16 slot 4
  Owner.seed buf 32 (buf+56) 2
  return buf

def inspect (ctx slot acc : Ptr) : SolanaM Ptr := do
  requireWritable acc 6028
  Govern.record acc (← loadU64 ctx 0) 88 0x51b763cb3a2c481a
  let pool := AccountView.dataPtr acc
  requireKeyEq (pool+10) (AccountView.keyPtr (← loadU64 ctx 8)) 6004
  SolanaM.require ((← loadU32 pool 42) == (← loadU32 slot 0) &&
    (← loadU16 pool 46) == 0) 6004
  return pool

theorem parts (ctx slot : Ptr) :
    Collect.shard ctx slot = (begin slot >>= fun buf =>
      Collect.lookup ctx buf 3 >>= inspect ctx slot) := by
  simp only [Collect.shard,begin,GovernRole.assoc,CreateInvoke.pureBind]
  rfl

def buffer (s : SvmState) := s.stackSp-64

def args (s : SvmState) (slot : Ptr) :=
  let p := buffer s
  let t := {s with stackSp := p}
  let u := (t.writeU64 (p+48) 0x656c74746573).writeU16 (p+56) 0
  let v := pair u p 0 (p+48) 6
  let w := pair v p 16 slot 4
  pair w p 32 (p+56) 2

theorem started (s : SvmState) (slot : Ptr) (space : 64 ≤ s.stackSp.toNat) :
    begin slot s = .ok (buffer s) (args s slot) ∧ Frame s (args s slot) 64 := by
  let p := buffer s
  have pos : p.toNat+64 = s.stackSp.toNat := by
    unfold p buffer
    rw [u64_sub_toNat_noWrap (by exact space),show (64:Ptr).toNat = 64 by rfl];omega
  have start : Below s {s with stackSp := p} p := ⟨rfl,fun _ _ => rfl⟩
  have a := writeWord start 48 0x656c74746573 (by change p.toNat+48+8 ≤ _;omega)
  have b := CashVaultBuffer.writeHalf a 56 0 (by change p.toNat+56+2 ≤ _;omega)
  have c := writePair b 0 (p+48) 6 (by change p.toNat+0+16 ≤ _;omega)
  have d := writePair c 16 slot 4 (by change p.toNat+16+16 ≤ _;omega)
  have e := writePair d 32 (p+56) 2 (by change p.toNat+32+16 ≤ _;omega)
  exact ⟨rfl,pos,e.keep,rfl⟩

def Derived (s : SvmState) (ctx slot : Ptr) (k : Key) :=
  Agrees (args s slot) ctx (buffer s) 3 k

variable {s : SvmState} {ctx slot : Ptr} {xs : List Raw} {used : List Key} {k : Key} {x : Raw}

theorem hit (v : View s ctx xs used) (room : 104 ≤ s.stackSp.toNat)
    (addr : Derived s ctx slot k) (sel : RiskWire.lookup xs k = some x) :
    ∃ acc u, Collect.shard ctx slot s = inspect ctx slot acc u ∧ Image (input u) acc x ∧
      View u ctx xs (k :: used) ∧ Effect s u ctx 104 := by
  obtain ⟨first,f⟩ := started s slot (by omega)
  have len := f.level
  obtain ⟨p,u,op,im,next,fr⟩ := visit (advance v f) (by omega) addr sel
  refine ⟨p,u,?_,im,next,chain (same f ctx) fr⟩
  rw [parts,CollectSequence.bind first,CollectSequence.bind op]

theorem missing (v : View s ctx xs used) (room : 104 ≤ s.stackSp.toNat)
    (addr : Derived s ctx slot k) (sel : RiskWire.lookup xs k = none) :
    ∃ u, Collect.shard ctx slot s = .err 6027 u ∧ Frame s u 104 := by
  obtain ⟨first,f⟩ := started s slot (by omega)
  have len := f.level
  obtain ⟨u,op,fr⟩ := CollectVisit.missing (advance v f) (by omega) addr sel
  refine ⟨u,?_,GovernInput.compose f fr⟩
  rw [parts,CollectSequence.bind first,CollectSequence.refused op]

end Program.CollectShard
