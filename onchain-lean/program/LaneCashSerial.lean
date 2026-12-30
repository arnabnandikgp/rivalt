import LaneCashAllocate
import BankReleaseBoot

namespace Program.LaneCashSerial
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts roles)
open LaneCashHost (separate)
open Governance (Env)
open BankWithdrawalTable (tailRows Witness)
open BankWithdrawalLayout (zone)
open GovernInput (Frame)
open BankTable (records)
open LaneCashAllocate (Slots Pointers)
open LaneCashBank (Bank)
variable {s z : SvmState} {ctx m : Ptr} {e : Env} {p len : Ptr} {xs : List SerializedAccSpec}
    {keys : Nat → Key} {i used : Nat}

def fixedRows (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Accounts :=
  let atIndex := BankTable.record s p xs
  ⟨atIndex 0,atIndex 1,atIndex 2,atIndex 3,atIndex 4,atIndex 5,atIndex 6,atIndex 7,atIndex 8⟩

def args (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : Slots :=
  ⟨OwnerPair.program p xs len,accPtr p xs 1,accPtr p xs 5⟩

theorem full (lo : 9 ≤ xs.length) :
    records s p xs = roles (fixedRows s p xs) ++ tailRows s p xs :=
  BankWithdrawalTable.full lo

structure Input (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (keys : Nat → Key) : Prop where
  wire : BankObserved.Input s p xs len
  witness : Witness xs
  canonical : BankAlias.Canonical xs keys
  enough : 9 ≤ xs.length

variable (h : Input s p len xs keys)

theorem table (h : Input s p len xs keys) : BankTable.Table s p xs len :=
  ⟨h.wire.wire,h.wire.low,h.witness.original⟩

structure Started (s z : SvmState) (p len ctx : Ptr) (xs : List SerializedAccSpec)
    (keys : Nat → Key) (e : Env) (used : Nat) (h : Input s p len xs keys) : Prop where
  frame : Frame s z (used+472)
  level : z.stackSp = ctx
  ptrs : Pointers z ctx (args p xs len)
  bank : Bank (zone (table h) keys) z ctx (tailRows s p xs) []
  time : ObserveTime.Values z (ctx+40) e.clock
  empty : CollectReset.Empty z ctx

include h

theorem distinct :
    ((records s p xs).map (·.account.key)).Nodup := by
  rw [records,List.range_eq_range']
  exact BankWithdrawalTable.nodup (i:=0) (m:=xs.length) h.witness h.canonical (by omega)

theorem separateRows (cap : xs.length ≤ 73) :
    separate (fixedRows s p xs) (tailRows s p xs) = true := by
  have all := distinct h
  rw [full h.enough,List.map_append,List.nodup_append] at all
  simp only [separate,Bool.and_eq_true,decide_eq_true_eq,List.all_eq_true,Bool.not_eq_true',
    Bool.eq_false_iff]
  refine ⟨⟨by rw [BankWithdrawalTable.length];omega,all.2.1⟩,?_⟩
  intro x mem hit
  have inside := List.contains_iff_mem.mp hit
  have pre : x.account.key ∈ (roles (fixedRows s p xs)).map (·.account.key) := by
    simp only [LaneCashHost.fixed,roles,List.map_cons,List.map_nil,List.mem_cons,
      List.not_mem_nil,or_false] at inside ⊢
    grind
  exact all.2.2 _ pre _ (List.mem_map_of_mem mem) rfl

end Program.LaneCashSerial
