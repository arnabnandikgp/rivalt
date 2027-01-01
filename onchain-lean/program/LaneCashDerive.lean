import LaneCashVisit

namespace Program.LaneCashDerive
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput CollectTable CollectView
open AccountView (dataPtr keyPtr)
open Governance (Env)
variable {s t u : SvmState} {ctx q acc pid domain : Ptr} {xs : List Raw} {used : List Key}
  {k dom : Key} {x : Raw} {e : Env}
open LaneCashLookup (select inspect)
open LaneEndCashFind (buf)
open LaneEndFind (answer)

open OwnerScratch

def args (s : SvmState) (d : Ptr) :=
  let b := buf s
  let t := {s with stackSp := b}
  let t := t.writeU64 (b+48) 0x68736163
  let t := pair t b 0 (b+48) 4
  let t := pair t b 16 (dataPtr d+10) 2
  pair t b 32 (b+52) 2

def staged (s : SvmState) (ctx : Ptr) := args s (s.readU64 (ctx+8))

def search (s : SvmState) (ctx : Ptr) :=
  LaneEndCashFind.search (staged s ctx) (buf s) 3 ((staged s ctx).readU64 ctx)

def address (s : SvmState) (ctx : Ptr) := answer (buf s+56) (search s ctx)

theorem initial (room : 96 ≤ s.stackSp.toNat) (d : Ptr) : Frame s (args s d) 96 := by
  let b := buf s
  have top : b.toNat+96 = s.stackSp.toNat := by
    unfold b buf
    rw [u64_sub_toNat_noWrap (by exact room),show (96:Ptr).toNat = 96 by rfl]
    omega
  have first : Below s {s with stackSp := b} b := ⟨rfl,fun _ _ => rfl⟩
  have name := writeWord first 48 0x68736163 (by change b.toNat+48+8 ≤ _;omega)
  have a := writePair name 0 (b+48) 4 (by change b.toNat+0+16 ≤ _;omega)
  have c := writePair a 16 (dataPtr d+10) 2 (by change b.toNat+16+16 ≤ _;omega)
  have z := writePair c 32 (b+52) 2 (by change b.toNat+32+16 ≤ _;omega)
  exact ⟨top,z.keep,rfl⟩

theorem call (s : SvmState) (ctx : Ptr) :
    LaneCashPool.ledger ctx s =
    (tryFindProgramAddress (buf s) 3 ((staged s ctx).readU64 ctx) (buf s+56) (buf s+88) >>= fun rc => do
      Owner.check (rc == 0)
      let a ← select ctx (buf s+56)
      inspect ((staged s ctx).readU64 ctx) (s.readU64 (ctx+8)) a : SolanaM Ptr) (staged s ctx) := by
  rw [LaneCashLookup.split]
  change (do
    let pid ← loadU64 ctx 0
    Owner.check ((← tryFindProgramAddress (buf s) 3 pid (buf s+56) (buf s+88)) == 0)
    let acc ← select ctx (buf s+56)
    inspect pid (s.readU64 (ctx+8)) acc : SolanaM Ptr) (staged s ctx) = _
  have read : loadU64 ctx 0 (staged s ctx) = .ok ((staged s ctx).readU64 ctx) (staged s ctx) := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero]
  rw [CollectSequence.bind read]

theorem found (v : View s ctx xs used) (room : 96 ≤ s.stackSp.toNat)
    (addr : address s ctx = some k) :
    ∃ t, Frame s t 96 ∧ AccountImage.KeyAt t (buf s+56) k ∧
      LaneCashPool.ledger ctx s =
        (select ctx (buf s+56) >>= inspect (s.readU64 ctx) (s.readU64 (ctx+8))) t := by
  have fr : Frame s (staged s ctx) 96 := initial room _
  obtain ⟨t,op,post,_,key⟩ := LaneEndCashFind.found fr rfl addr
  have low := v.lo
  have high := v.hi
  have pid : (staged s ctx).readU64 ctx = s.readU64 ctx :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j _ _ => fr.keep j (by omega))
  have step : (fun _ : SvmState => search s ctx) s = .ok 0 t := op
  refine ⟨t,post,key,?_⟩
  rw [call,CollectSequence.bind step,pid]
  rfl

theorem selected (v : View s ctx xs used) (room : 96 ≤ s.stackSp.toNat)
    (addr : address s ctx = some k) (sel : RiskWire.lookup xs k = some x) :
    ∃ acc u, Image (input u) acc x ∧ View u ctx xs (k::used) ∧ Effect s u ctx 96 ∧
      LaneCashPool.ledger ctx s = inspect (s.readU64 ctx) (s.readU64 (ctx+8)) acc u := by
  obtain ⟨t,fr,key,eq⟩ := found v room addr
  obtain ⟨a,u,run,im,next,post⟩ := LaneCashVisit.found (advance v fr) key sel
  exact ⟨a,u,im,next,chain (same fr ctx) post,eq.trans (CollectSequence.bind run _)⟩

theorem missing (v : View s ctx xs used) (room : 96 ≤ s.stackSp.toNat)
    (addr : address s ctx = some k) (sel : RiskWire.lookup xs k = none) :
    ∃ t, Frame s t 96 ∧ LaneCashPool.ledger ctx s = .err 6013 t := by
  obtain ⟨t,fr,key,eq⟩ := found v room addr
  exact ⟨t,fr,eq.trans (CollectSequence.refused (LaneCashVisit.missing (advance v fr) key sel) _)⟩

end Program.LaneCashDerive
