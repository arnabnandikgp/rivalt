import CancelAliasKeep

namespace Program.CancelAliasGroups
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind refused)
open CancelAliasWindow (Window)
open CancelIsolatedIndex (count)
open CancelAliasMask (Original)
open PlacementCrossVisit (ordinal)
variable {s t u v w z : SvmState} {ctx p len ma a q n : Ptr}
    {xs : List SerializedAccSpec} {m d i k : Nat}

open CancelWalkGroups (block)
variable {b : CollectRows.Book}

def Through (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len ctx : Ptr)
    (m i : Nat) := ∃ d, d ≤ 240*i ∧ Window s t p xs len ctx (m+d)

theorem address (op : inputAddr a 96 s = .ok q t) :
    t = s ∧ 0x400000000 ≤ q.toNat ∧ q.toNat+96 < 2^64 := by
  simp only [inputAddr,bind_ok_iff,OwnerContext.one,require_ok_iff,pure_ok_iff] at op
  obtain ⟨_,⟨lo,rfl⟩,_,⟨hi,rfl⟩,eq,same⟩ := op
  rw [eq]
  have high := UInt64.le_iff_toNat_le.mp (of_decide_eq_true hi)
  change _ ≤ 2^64-1-96 at high
  exact ⟨same,UInt64.le_iff_toNat_le.mp (of_decide_eq_true lo),by omega⟩

theorem advance (h : Through s t p xs len ctx m i) (_cap : i < 16)
    (room : m+240*(i+1) ≤ s.stackSp.toNat)
    (ok : CancelKeeperWalk.visit ctx ma (ordinal i) t = .ok () u) :
    Through s u p xs len ctx m (i+1) := by
  obtain ⟨d,small,win⟩ := h
  have lev := win.view.frame.level
  rw [CancelKeeperWalk.visit,bind_ok_iff] at ok
  obtain ⟨q,v,addr,rest⟩ := ok
  obtain ⟨rfl,lo,hi⟩ := address addr
  rw [bind_ok_iff] at rest
  obtain ⟨a,w,op,tail⟩ := rest
  obtain ⟨fr,bits⟩ := CancelAliasSnapshot.snapshot win (by omega) op
  have post := CancelAliasWindow.effect win fr bits
  have depth := fr.level
  obtain ⟨k,bound,next⟩ := CancelAliasKeep.record (n:=ordinal i) (a:=a) post (by omega) lo hi tail
  exact ⟨d+192+k,by omega,by rw [← Nat.add_assoc,← Nat.add_assoc];exact next⟩

theorem segment (room : m+240*n.toNat ≤ s.stackSp.toNat)
    (limit : i+k ≤ 16) (h : Through s t p xs len b.ctx m (min n.toNat i))
    (ok : block b n i k t = .ok () u) :
    Through s u p xs len b.ctx m (min n.toNat (i+k)) := by
  induction k generalizing i t with
  | zero => cases ok;exact h
  | succ k ih =>
    rw [block] at ok
    have eq : (ordinal i).toNat = i := by rw [ordinal,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    split at ok
    · rename_i stop
      rw [UInt64.le_iff_toNat_le,eq] at stop
      cases ok
      rwa [show min n.toNat (i+(k+1)) = min n.toNat i by omega]
    · rename_i more
      rw [UInt64.le_iff_toNat_le,eq] at more
      rw [show min n.toNat i = i by omega] at h
      rw [bind_ok_iff,OwnerContext.one] at ok
      obtain ⟨v,first,rest⟩ := ok
      have entered := advance h (by omega) (by omega) first
      rw [show i+(k+1) = i+1+k by omega]
      exact ih (i:=i+1) (by omega)
        (by rw [show min n.toNat (i+1) = i+1 by omega];exact entered) rest

theorem group (room : m+240*n.toNat ≤ s.stackSp.toNat) (cap : i+4 ≤ 16)
    (h : Through s t p xs len b.ctx m (min n.toNat i))
    (ok : CancelKeeperWalk.group b.ctx b.p n (ordinal i) t = .ok () u) :
    Through s u p xs len b.ctx m (min n.toNat (i+4)) := by
  rw [CancelWalkGroups.four] at ok
  exact segment room cap h ok

end Program.CancelAliasGroups
