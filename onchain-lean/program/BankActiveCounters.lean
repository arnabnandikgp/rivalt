import BankActiveAssets

namespace Program.BankActiveCounters
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority BankTable BankActivePost
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {i j n : Nat}
open BankActiveInput GovernInput GovernCheck
variable {used : Nat} {w : SvmState}
open BankActiveAuthority

/-! Require address agreement only on actual successful prefixes.
The caller does not supply the return code, stack effect or header checks. -/
def Matches (e : Env) (m a : Raw) (s : SvmState) (mp p pid : Ptr) :=
  e.derive (ActivateCounterKey.seeds m a) =
    ActivateCounterKey.result (ActivateCounterKey.buf s) (ActivateCounterKey.search s mp p pid)

structure Lookups (s : SvmState) (x : ActivateAdmission.Slots) (e : Env)
    (r : ActivateAdmission.Rows) : Prop where
  first : Matches e r.m r.c0 s x.m x.c0 x.pid
  second : ∀ i t, Activate.counter x.m x.c0 x.pid s = .ok i t → Matches e r.m r.c1 t x.m x.c1 x.pid
  third : ∀ i j t u, Activate.counter x.m x.c0 x.pid s = .ok i t →
    Activate.counter x.m x.c1 x.pid t = .ok j u → Matches e r.m r.c2 u x.m x.c2 x.pid
  fourth : ∀ i j k t u v, Activate.counter x.m x.c0 x.pid s = .ok i t →
    Activate.counter x.m x.c1 x.pid t = .ok j u → Activate.counter x.m x.c2 x.pid u = .ok k v →
    Matches e r.m r.c3 v x.m x.c3 x.pid

theorem counter (h : Accounts s p xs len e keys) (frame : Frame s t used) (bound : used ≤ 1168)
    (lo : 10 ≤ i) (hi : i < 14)
    (matchKey : Matches e (row s p xs 3) (row s p xs i) t (accPtr p xs 3) (accPtr p xs i)
      (OwnerPair.program p xs len)) :
    ActivateCounterKey.Linked t (accPtr p xs 3) (accPtr p xs i) (OwnerPair.program p xs len)
      (row s p xs 3) (row s p xs i) e := by
  have slot := h.counter i lo hi
  have room := h.bank.room
  have level := frame.level
  exact ⟨account h frame slot,BankTable.size.trans slot.width,address h frame h.market.index,
    pid h frame,matchKey,fun _ => BankCounterFrame.returned (by omega)⟩

theorem counters (h : Accounts s p xs len e keys) (frame : Frame s t 856)
    (svc : Lookups t (ActivateRoute.slots p xs len) e (rows s p xs)) :
    ActivateCounters.Linked t (accPtr p xs 3) (accPtr p xs 10) (accPtr p xs 11)
      (accPtr p xs 12) (accPtr p xs 13) (OwnerPair.program p xs len) e
      (row s p xs 3) (row s p xs 10) (row s p xs 11) (row s p xs 12) (row s p xs 13) := by
  let x := ActivateRoute.slots p xs len
  have one := counter h frame (by decide) (i := 10) (by decide) (by decide) svc.first
  have before (i : UInt64) (u : SvmState) (a : Activate.counter x.m x.c0 x.pid t = .ok i u) :
      Frame s u 960 := compose frame (ActivateCounter.committed one a).2.2
  have two (i : UInt64) (u : SvmState) (a : Activate.counter x.m x.c0 x.pid t = .ok i u) :=
    counter h (before i u a) (by decide) (i := 11) (by decide) (by decide) (svc.second i u a)
  have middle (i j : UInt64) (u v : SvmState) (a : Activate.counter x.m x.c0 x.pid t = .ok i u)
      (b : Activate.counter x.m x.c1 x.pid u = .ok j v) : Frame s v 1064 :=
    compose (before i u a) (ActivateCounter.committed (two i u a) b).2.2
  have three (i j : UInt64) (u v : SvmState) (a : Activate.counter x.m x.c0 x.pid t = .ok i u)
      (b : Activate.counter x.m x.c1 x.pid u = .ok j v) :=
    counter h (middle i j u v a b) (by decide) (i := 12) (by decide) (by decide) (svc.third i j u v a b)
  refine ⟨BankActiveInput.distinct h.bank.table h.bank.canonical h.bank.count,one,two,three,?_⟩
  intro i j k u v w a b c
  have last := compose (middle i j u v a b) (ActivateCounter.committed (three i j u v a b) c).2.2
  exact counter h last (by decide) (i := 13) (by decide) (by decide) (svc.fourth i j k u v w a b c)

end Program.BankActiveCounters
