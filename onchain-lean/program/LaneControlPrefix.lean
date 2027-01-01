import LaneControlAccess

namespace Program.LaneControlPrefix
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneControlRoute
open MakerDynamic (data name)
open GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankOriginal (Unique)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : LaneControlRule.Env} {keys : Nat → Key}

open LaneControlAccess
open LaneControlFront (Front start)
open BankSetupSearch (base)
variable {seeds : Ptr}

def preflight (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Ptr := do
  gate p len xs
  identify p len xs
  let seeds ← signer p len xs
  ready p len xs
  return seeds

def finish (p : Ptr) (xs : List SerializedAccSpec) (seeds : Ptr) : SolanaM Unit := do
  send p xs seeds
  verify p xs
  LaneControl.advance (lane p xs)

structure Staged (s v : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (seeds : Ptr) : Prop where
  identity : ∃ t u, identify p len xs s = .ok () t ∧ signer p len xs t = .ok seeds u ∧
    ready p len xs u = .ok () v ∧ seeds = base t ∧ Frame s t 216 ∧ Frame s u 376
  frame : Frame s v 424

variable (h : Context s p len xs e)
include h

theorem route : LaneControl.entry p s =
    (preflight p len xs >>= finish p xs) s := by
  rw [dispatch h.table.wire h.table.below (by have := h.count;omega) h.tag]
  simp only [preflight,finish,LaneControlRoute.run,GovernRole.assoc,CreateInvoke.pureBind]

theorem parts :
    preflight p len xs s = .ok seeds v ↔
    Front s p xs e ∧ ∃ t u, identify p len xs s = .ok () t ∧
      signer p len xs t = .ok seeds u ∧ ready p len xs u = .ok () v := by
  simp only [preflight,bind_ok_iff,OwnerContext.one,pure_ok_iff,start h.table h.count h.pid]
  constructor
  · rintro ⟨_,⟨first,rfl⟩,t,id,_,u,found,_,go,rfl,rfl⟩
    exact ⟨first,t,u,id,found,go⟩
  · rintro ⟨first,t,u,id,found,go⟩
    exact ⟨_,⟨first,rfl⟩,t,id,seeds,u,found,v,go,rfl,rfl⟩

theorem staged (ok : preflight p len xs s = .ok seeds v) :
    request s p len xs e ∧ Staged s v p len xs seeds := by
  obtain ⟨first,t,u,id,found,go⟩ := (parts h).mp ok
  obtain ⟨key,fr⟩ := signerFrame h first id found
  have last := LaneControlReady.late h.table h.count first fr h.room h.align
  have linked := auth h first
  exact ⟨(LaneControlAccess.split h).mpr ⟨first,linked.iff.mp ⟨_,id⟩,
      (controller h first id).mp ⟨_,_,found⟩,last.iff.mp ⟨_,go⟩⟩,
    ⟨⟨t,u,id,found,go,key,linked.frame _ id,fr⟩,compose fr (last.frame _ go)⟩⟩

theorem decision : (∃ seeds v, preflight p len xs s = .ok seeds v) ↔ request s p len xs e := by
  constructor
  · rintro ⟨_,_,ok⟩
    exact (staged h ok).1
  intro yes
  obtain ⟨first,linked,sign,late⟩ := (LaneControlAccess.split h).mp yes
  obtain ⟨t,id⟩ := (auth h first).iff.mpr linked
  obtain ⟨k,u,found⟩ := (controller h first id).mpr sign
  have fr := (signerFrame h first id found).2
  obtain ⟨v,go⟩ := (LaneControlReady.late h.table h.count first fr h.room h.align).iff.mpr late
  exact ⟨k,v,(parts h).mpr ⟨first,t,u,id,found,go⟩⟩

theorem refused (no : ¬ request s p len xs e) :
    ∃ code t, preflight p len xs s = .err code t ∧ LaneControl.entry p s = .err code t ∧
      OwnerReceipt.visible s (.err code t) = s := by
  cases eq : preflight p len xs s with
  | err code t =>
    rw [route h]
    exact ⟨code,t,rfl,by simp only [Bind.bind,SolanaM.bind,eq],rfl⟩
  | ok k t => exact (no ((decision h).mp ⟨k,t,eq⟩)).elim

end Program.LaneControlPrefix
