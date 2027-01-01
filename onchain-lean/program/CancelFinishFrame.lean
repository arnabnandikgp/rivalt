import CancelFinishSnapshot
import CancelAliasWalk

namespace Program.CancelFinishFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlacementIndividualAliasSearch (derive start)
open CollectView (View Effect)
open CollectSelected (Found)
variable {s t u v w z : SvmState} {ctx p len q acc slot buf pid n a : Ptr}
    {extra : List Raw} {used : List Key} {f : Found} {domain : Ptr}
variable {ip : Raw} {amount : Ptr}

theorem init (room : 96 ≤ s.stackSp.toNat) (cash : Ptr) :
    let b := s.stackSp-96
    b.toNat+96 = s.stackSp.toNat ∧
    ∃ t, CancelKeeperTotals.start b cash {s with stackSp := b} = .ok () t ∧
      GovernInput.Frame s t 96 := by
  intro b
  have eq : b.toNat+96 = s.stackSp.toNat := by
    unfold b
    rw [u64_sub_toNat_noWrap (by exact room),show (96:Ptr).toNat = 96 by rfl]
    omega
  have hi := s.stackSp.toNat_lt
  obtain ⟨t,op,frame,_⟩ := CancelKeeperBalance.reset {s with stackSp := b}
    (show PlacementArea.Space b by unfold PlacementArea.Space;omega) cash
  exact ⟨eq,t,op,by rw [frame.level];exact eq,
    fun j ge => frame.keep j (.inr (by omega)),frame.quiet⟩

/-- Isolated keeper checks use their own 96 bytes. The only alteration
to the original context is the mask of accounts used for the snapshot. -/
theorem kept (h : View s ctx extra used) (room : 336 ≤ s.stackSp.toNat)
    (data : BytesAt s p ip.data) (size : ip.data.length = 157)
    (high : 0x400000000 ≤ p.toNat)
    (ok : CancelKeeperWalk.isolated ctx p amount s = .ok () z) :
    ∃ k, k ≤ 48 ∧ Effect s z ctx (288+k) ∧
      ∃ r m, View z ctx extra (r :: m :: used) := by
  let b := s.stackSp-96
  have alloc : stackAlloc 96 s = .ok b {s with stackSp := b} := rfl
  obtain ⟨eq,t,op,fr⟩ := init (s:=s) (by omega) (s.readU64 (p+45))
  change b.toNat+96 = _ at eq
  rw [CancelKeeperWalk.isolated,bind (RouteRule.wordLoad ..),bind alloc,bind op,
    bind_ok_iff] at ok
  obtain ⟨risk,u,snap,last⟩ := ok
  have lev := fr.level
  obtain ⟨effect,r,m,view⟩ := CancelFinishSnapshot.snapshot
    (CollectView.advance h fr) (by omega) snap
  have depth := effect.level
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
  refine ⟨k,limit,⟨by rw [fin.level];omega,?_,fin.quiet.trans (checked.trace.trans out.trace)⟩,
    r,m,CollectArrange.view (CollectView.advance view checked) fin.level ?_⟩
  · intro j ge skip
    exact (fin.keep j (.inr (by omega))).trans ((checked.keep j (by omega)).trans (out.keep j ge skip))
  · intro j ge
    exact fin.keep j (.inr (by omega))

end Program.CancelFinishFrame
