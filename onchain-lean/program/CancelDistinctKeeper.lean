import CancelChoosePacked
import CancelAliasSnapshot

namespace Program.CancelDistinctKeeper
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open CancelAliasWindow (Window)
open CollectView (Effect)
open GovernInput (Frame compose)
open CancelAliasMask (Original)
variable {s t u v w z bank : SvmState} {ctx p len q amount a acc : Ptr}
    {xs : List SerializedAccSpec} {m n : Nat} {ip : Raw}

/-- Follow the mask before the witness list is known to contain only
original slots. The two snapshot lookups can only set original bits. -/
theorem kept (h : Window bank s q xs len ctx m) (room : 336 ≤ s.stackSp.toNat)
    (data : BytesAt s p ip.data) (size : ip.data.length = 157)
    (high : 0x400000000 ≤ p.toNat)
    (ok : CancelKeeperWalk.isolated ctx p amount s = .ok () z) :
    ∃ k, k ≤ 48 ∧ Effect s z ctx (288+k) ∧ Original xs (z.readU64 (ctx+32)) := by
  let b := s.stackSp-96
  have alloc : stackAlloc 96 s = .ok b {s with stackSp := b} := rfl
  obtain ⟨eq,t,op,fr⟩ := CancelFinishFrame.init (s:=s) (by omega) (s.readU64 (p+45))
  change b.toNat+96 = _ at eq
  rw [CancelKeeperWalk.isolated,bind (RouteRule.wordLoad ..),bind alloc,bind op,
    bind_ok_iff] at ok
  obtain ⟨risk,u,snap,last⟩ := ok
  have lev := fr.level
  obtain ⟨effect,bits⟩ := CancelAliasSnapshot.snapshot
    (CancelAliasWindow.advance h fr) (by omega) snap
  have depth := effect.level
  have bound : bank.stackSp.toNat ≤ 0x400000000 := h.view.bank.low
  have cap := h.hi
  have floor := h.lo
  have span := data.fits
  rw [size] at span
  have addr : (p+53).toNat = p.toNat+53 := u64_add_ofNat_toNat_noWrap (k:=53) (by omega)
  have area : PlacementArea.Space b := by unfold PlacementArea.Space;omega
  rw [bind_ok_iff] at last
  obtain ⟨found,v,add,assess⟩ := last
  obtain ⟨k,w,limit,checked,total⟩ := CancelAliasWrites.add area
    ⟨by omega,by omega,by omega⟩ add
  have fin := total.thenDo (CancelAliasWalk.finish area assess)
  have out := CollectView.chain (CollectView.same fr _) effect
  have stack := checked.level
  have step : Effect s z ctx (288+k) := by
    refine ⟨by rw [fin.level];omega,?_,fin.quiet.trans (checked.trace.trans out.trace)⟩
    intro j ge skip
    exact (fin.keep j (.inr (by omega))).trans ((checked.keep j (by omega)).trans (out.keep j ge skip))
  have off : (ctx+32).toNat = ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  have same : z.readU64 (ctx+32) = u.readU64 (ctx+32) := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j ge _
    exact (fin.keep j (.inr (by omega))).trans (checked.keep j (by omega))
  exact ⟨k,limit,step,by rw [same];exact bits⟩

end Program.CancelDistinctKeeper
