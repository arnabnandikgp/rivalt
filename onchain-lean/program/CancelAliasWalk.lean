import CancelAliasGroups
import CancelWalkResult

namespace Program.CancelAliasWalk
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind refused)
open CancelAliasWindow (Window)
open CancelIsolatedIndex (count)
open CancelAliasMask (Original)
open PlacementCrossVisit (ordinal)
variable {s t u v w z : SvmState} {ctx p len ma a q n : Ptr}
    {xs : List SerializedAccSpec} {m d i k : Nat}

open CancelAliasGroups (Through group)
open CancelWalkGroups (walk)
open CancelWalkDecision (evaluate)
variable {b : CollectRows.Book} {amount total : Ptr} {done : Bool}

theorem walked (h : Window s t p xs len b.ctx m)
    (room : m+240*n.toNat ≤ s.stackSp.toNat) (cap : n.toNat ≤ 16)
    (ok : walk b.ctx b.p amount n t = .ok () u) :
    Through s u p xs len b.ctx m n.toNat := by
  have hi := CancelAliasKeep.high h
  have point := PlacementCrossFrame.pos hi
  have flag := CancelAliasKeep.flag h 80 (by decide) 0
  obtain ⟨v,run,frame,_⟩ := CancelKeeperBalance.reset (t.writeU64 (b.ctx+80) 0)
    (show PlacementArea.Space (b.ctx+160) by unfold PlacementArea.Space;omega) amount
  have init := CancelAliasKeep.totals flag frame
  have write : storeU64 b.ctx 80 0 t = .ok () (t.writeU64 (b.ctx+80) 0) := rfl
  rw [walk,bind write,bind run] at ok
  simp only [bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨a,first,w,second,z,third,last⟩ := ok
  have zero : Through s v p xs len b.ctx m (min n.toNat 0) :=
    ⟨0,Nat.zero_le _,init⟩
  have one := group (i:=0) (b:=b) room (by decide) zero first
  have two := group (i:=4) (b:=b) room (by decide) one second
  have three := group (i:=8) (b:=b) room (by decide) two third
  have four := group (i:=12) (b:=b) room (by decide) three last
  rwa [Nat.min_eq_left (show n.toNat ≤ 12+4 from cap)] at four

theorem finish {seen sorted : Bool} (h : PlacementArea.Space a)
    (ok : CancelKeeperRow.assess a amount total sorted seen t = .ok () u) :
    PlacementArea.Frame t u a := by
  rw [CancelKeeperRow.assess,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨v,guard,op⟩ := ok
  obtain ⟨_,eq⟩ := (require_ok_iff ..).mp guard
  subst v
  obtain ⟨v,mul,out⟩ := WideOperation.times t (h.fit 5) a 100
  erw [CancelKeeperTotals.finish,bind mul,bind (WideOperation.sign v (a+48)),
    bind (WideOperation.less v (a+80) (a+48)),require_ok_iff] at op
  have same := op.2
  subst u
  exact h.step 5 out

theorem evaluated (h : Window s t p xs len ctx m)
    (ok : evaluate ctx amount total (count xs) t = .ok done u) :
    Window s u p xs len ctx m ∧ PlacementExtras.complete (count xs) (u.readU64 (ctx+32)) = done := by
  have hi := CancelAliasKeep.high h
  have point : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k:=160) (by omega)
  rw [evaluate,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),
    bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨v,assess,tail⟩ := ok
  have out := finish (by unfold PlacementArea.Space;omega) assess
  rw [bind (RouteRule.wordLoad ..),pure_ok_iff] at tail
  obtain ⟨rfl,rfl⟩ := tail
  exact ⟨CancelAliasKeep.totals h out,rfl⟩

theorem scanned (h : Window s t p xs len b.ctx m)
    (room : m+240*n.toNat ≤ s.stackSp.toNat) (cap : n.toNat ≤ 16)
    (ok : CancelWalkResult.run b.ctx b.p amount n total (count xs) t = .ok done u) :
    Through s u p xs len b.ctx m n.toNat ∧ (done = true → CancelIsolatedIndex.Original xs) := by
  rw [CancelWalkResult.run,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨v,op,test⟩ := ok
  obtain ⟨d,bound,post⟩ := walked h room cap op
  obtain ⟨win,eq⟩ := evaluated post test
  exact ⟨⟨d,bound,win⟩,fun yes => CancelAliasMask.complete h.view.bank.wire h.view.many
    h.view.cap win.view.prior (eq.trans yes)⟩

end Program.CancelAliasWalk
