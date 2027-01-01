import PlacementIndividualAliasWindow

namespace Program.PlacementIndividualAliasLocate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlacementSeekMask (Original)
open PlacementBankTail (count)
variable {s t u v w z : SvmState} {ctx p len q acc slot buf pid n a : Ptr}
    {xs : List SerializedAccSpec} {m d i : Nat}

open PlacementIndividualAliasSearch (derive start)
open CollectView (Effect)
open CollectLookup (mark)
open PlacementIndividualAliasWindow (Window effect advance lookup)
open CollectSelected (Found)
variable {f : Found} {domain : Ptr}

theorem arranged (h : Window s t p xs len ctx m) (fr : Effect t u ctx 152)
    (prior : Original xs (u.readU64 (ctx+32))) (slot domain : Ptr)
    (depth : (CollectMarket.buffer t).toNat+112 = t.stackSp.toNat) :
    let y := CollectArrange.args u slot domain (CollectMarket.buffer t)
    Effect t y ctx 152 ∧ Original xs (y.readU64 (ctx+32)) := by
  intro y
  have limit := t.stackSp.toNat_lt
  have top := s.stackSp.toNat_lt
  have lo := h.lo
  have hi := h.hi
  have keep := CollectArrange.keep u slot domain (b:=CollectMarket.buffer t) (by omega)
  have pos : (ctx+32).toNat = ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  have same : y.readU64 (ctx+32) = u.readU64 (ctx+32) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => keep j (by omega))
  exact ⟨⟨fr.level,fun j ge away => (keep j (by omega)).trans (fr.keep j ge away),fr.trace⟩,
    by rw [same];exact prior⟩

/-- Both marked bits must come from successful original-slot selections.
The second address call overwrites the old seed scratch only. -/
theorem locate (h : Window s t p xs len ctx m) (room : 192 ≤ t.stackSp.toNat)
    (ok : CollectSelected.locate ctx slot t = .ok f u) :
    Effect t u ctx 192 ∧ Original xs (u.readU64 (ctx+32)) ∧
      0x400000000 ≤ f.risk.toNat ∧ f.risk.toNat+331 < 2^64 := by
  rw [CollectPath.split,CollectPath.run,bind_ok_iff] at ok
  obtain ⟨b,v,beginOp,next⟩ := ok
  obtain ⟨rfl,fr⟩ := start (by omega) beginOp
  have firstLevel := fr.level
  rw [bind_ok_iff] at next
  obtain ⟨state,w,hit,last⟩ := next
  obtain ⟨first,bits,_⟩ := lookup (advance h fr) (by omega) hit
  rw [CollectPath.finish,bind_ok_iff,OwnerContext.one] at last
  obtain ⟨y,valid,step⟩ := last
  have ro := LaneCashProbe.state state (t.readU64 ctx) (CollectMarket.buffer t) w
  have same : y = w := by rw [valid] at ro;exact ro
  subst y
  rw [bind (CollectArrange.run ..),bind_ok_iff] at step
  obtain ⟨risk,z,op,done⟩ := step
  rw [pure_ok_iff] at done
  obtain ⟨rfl,rfl⟩ := done
  obtain ⟨saved,marked⟩ := arranged h (CollectView.chain (CollectView.same fr _) first)
    bits slot (t.readU64 (ctx+8)) (CollectMarket.depth (by omega))
  have level := saved.level
  obtain ⟨second,out,low,fit⟩ := lookup (effect h saved marked) (by omega) op
  exact ⟨CollectView.chain saved second,out,low,fit⟩

end Program.PlacementIndividualAliasLocate
