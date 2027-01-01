import CancelAliasSnapshot
import CancelAliasWrites
import CancelWalkGroups

namespace Program.CancelAliasKeep
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind refused)
open CancelAliasWindow (Window)
open CancelIsolatedIndex (count)
open CancelAliasMask (Original)
open PlacementCrossVisit (ordinal)
variable {s t u v w z : SvmState} {ctx p len ma a q n : Ptr}
    {xs : List SerializedAccSpec} {m d i k : Nat}

variable (h : Window s t p xs len ctx m)
include h

theorem high : ctx.toNat+256 ≤ 0x400000000 :=
  Nat.le_trans h.hi h.view.bank.low

/-- The saved remaining-account count, bitmap and list head are
disjoint from both flags and every accumulator cell. -/
theorem keep (sp : u.stackSp = t.stackSp) (tr : traceOf u = traceOf t)
    (eq : ∀ j : Ptr, (ctx.toNat+24 ≤ j.toNat ∧ j.toNat < ctx.toNat+40) ∨
        (ctx.toNat+152 ≤ j.toNat ∧ j.toNat < ctx.toNat+160) ∨
        ctx.toNat+256 ≤ j.toNat → u.mem j = t.mem j) :
    Window s u p xs len ctx m := by
  have hi := high h
  have old := h.view
  have same (off : Ptr) (bound : off.toNat = 24 ∨ off.toNat = 32 ∨ off.toNat = 152) :
      u.readU64 (ctx+off) = t.readU64 (ctx+off) := by
    have pos : (ctx+off).toNat = ctx.toNat+off.toNat := u64_add_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => eq j (by omega))
  refine ⟨⟨old.bank,⟨by rw [sp];exact old.frame.level,?_,tr.trans old.frame.trace⟩,
    old.many,old.cap,(same 24 (by decide)).trans old.size,(same 152 (by decide)).trans old.start,
    old.below,by rw [same 32 (by decide)];exact old.prior⟩,by rw [sp];exact h.lo,h.hi⟩
  exact fun j ge => (eq j (.inr (.inr (Nat.le_trans h.hi ge)))).trans (old.frame.keep j ge)

theorem totals (fr : PlacementArea.Frame t u (ctx+160)) : Window s u p xs len ctx m := by
  have hi := high h
  have a : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k:=160) (by omega)
  exact keep h fr.level fr.quiet (fun j le => fr.keep j (by omega))

theorem flag (off : Ptr) (bound : off.toNat = 16 ∨ off.toNat = 80) (value : Ptr) :
    Window s (t.writeU64 (ctx+off) value) p xs len ctx m := by
  have hi := high h
  have pos : (ctx+off).toNat = ctx.toNat+off.toNat := u64_add_toNat_noWrap (by omega)
  exact keep h rfl rfl (fun j le => MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega))

theorem order (ok : CancelWalkFlags.check ctx q n t = .ok () u) :
    Window s u p xs len ctx m := by
  rw [CancelWalkFlags.check] at ok
  split at ok
  · rw [bind (RouteRule.intLoad ..),bind (RouteRule.intLoad ..)] at ok
    split at ok
    · change SvmStep.ok () (t.writeU64 (ctx+16) 1) = .ok () u at ok
      cases ok;exact flag h 16 (by decide) 1
    · cases ok;exact h
  · cases ok;exact h

theorem record (space : 48 ≤ t.stackSp.toNat)
    (lo : 0x400000000 ≤ q.toNat) (fit : q.toNat+96 < 2^64)
    (op : CancelWalkAdd.record ctx q n a t = .ok () u) :
    ∃ k, k ≤ 48 ∧ Window s u p xs len ctx (m+k) := by
  have hi := high h
  have low := h.lo
  have pos : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k:=160) (by omega)
  rw [CancelWalkAdd.record,bind (RouteRule.wordLoad ..),bind_ok_iff] at op
  obtain ⟨seen,v,add,rest⟩ := op
  obtain ⟨k,w,cap,fr,eff⟩ := CancelAliasWrites.add (by unfold PlacementArea.Space;omega)
    ⟨space,by omega,by omega⟩ add
  have now := totals (CancelAliasWindow.advance h fr) eff
  have mark := flag now 80 (by decide) (if seen then 1 else 0)
  refine ⟨k,cap,order (n:=n) (q:=q) mark ?_⟩
  exact rest

end Program.CancelAliasKeep
