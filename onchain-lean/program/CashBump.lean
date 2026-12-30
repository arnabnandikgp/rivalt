import CashStore

namespace Program.CashBump
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts CashEntry OwnerImage OwnerEvents FundSpec CashPlan ObserveWrite CashStore

theorem checked (s : SvmState) (p i v : Ptr) (read : s.readU64 (p+i) = v) :
    Spec s (Owner.bump p i) (Transfer.next v = some (v+1))
      (fun t => t = s.writeU64 (p+i) (v+1)) := by
  have step := OwnerProof.bumpStep s p i
  rw [read] at step
  constructor
  · intro h
    rw [h] at step
    exact ⟨_,step⟩
  · intro t ok
    rw [step] at ok
    split at ok
    · contradiction
    · rename_i n h
      obtain rfl := CashPlan.next h
      cases ok
      exact ⟨h,rfl⟩

variable {s t : SvmState} {mp lp : Ptr} {m l : Raw} {b : Balances}

theorem unchanged {s : SvmState} {p : Ptr} {a : Raw} {i j : Nat} {v : UInt64}
    (im : BytesAt s p (write64 a.data i v)) (room : j+8 ≤ a.data.length)
    (size : i+8 ≤ a.data.length) (sep : i+8 ≤ j) :
    s.readU64 (p+UInt64.ofNat j) = word a j := by
  have value := read64 im j (by rw [length64 _ _ _ size];exact room)
  rw [disjoint64 _ _ _ size j 8 (.inr sep)] at value
  rw [word,← value,UInt64.ofNat_toNat]

def both (mp lp : Ptr) : SolanaM Unit := do
  Owner.bump lp 68
  Owner.bump mp 101

theorem run (h : Images s mp lp m l b) (n : UInt64) (w : Bool) (wallet : UInt64)
    (store : Stores s t mp lp (write64 m.data 83 (b.funds.cash + delta n w))
      (write64 l.data 44 (b.funds.active + delta n w))) :
    Spec t (both mp lp) (Counters b) (fun u =>
      Stores s u mp lp (margin m (post b n w wallet)) (ledger l (post b n w wallet))) := by
  have ml := h.ms
  have ll := h.ls
  have first : t.readU64 (lp+68) = b.ledgerSeq :=
    (unchanged (a := l) (j := 68) store.la (by omega) (by omega) (by decide)).trans h.first
  unfold both Counters
  apply (checked _ _ _ _ first).seq
  rintro _ _ rfl
  have step := store.right h.sep 68 (b.ledgerSeq+1)
  have second : (t.writeU64 (lp+68) (b.ledgerSeq+1)).readU64 (mp+101) = b.marginSeq :=
    (unchanged (a := m) (j := 101) step.ma (by omega) (by omega) (by decide)).trans h.second
  apply (checked _ _ _ _ second).map Iff.rfl
  rintro _ _ rfl
  exact step.left h.sep 101 (b.marginSeq+1)

end Program.CashBump
