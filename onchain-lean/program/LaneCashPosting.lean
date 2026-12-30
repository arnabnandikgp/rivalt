import LaneCashShift

namespace Program.LaneCashPosting
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideMemory (value Fits Apart Stored)
open LaneCashBacking (Allocation space)
open LaneCashDebt (charge dust)
open LaneEndCredit (limit total)
variable {s t u v z : SvmState} {ctx ip l pool seq : Ptr}
    {a : Allocation} {d f : Nat}
open LaneCashJournal (Layout Reads book finish locate)

open LaneCashShift (Ready)
def room (a : Allocation) (d f : Nat) :=
  a.pool + d < 2^128 ∧ a.surplus + dust d f < 2^128 ∧ a.sequence+1 < 2^64

theorem increment {x : Ptr} {n : Nat} (read : x.toNat = n) (ok : n+1 < 2^64) :
    Transfer.next x = some (UInt64.ofNat (n+1)) := by
  cases eq : Transfer.next x with
  | none => exact False.elim (BankActivationResult.full.mp eq (by rw [read];exact ok))
  | some y => rw [← read,← BankSampleWords.increment eq,UInt64.ofNat_toNat]

theorem fits (h : Ready t ctx l pool a d f) :
    (∃ seq, CollectPost.Allowed t pool (ctx+160) seq) ↔ room a d f := by
  simp only [CollectPost.Allowed,h.principal,h.residual,room]
  constructor
  · rintro ⟨seq,left,right,next⟩
    have lim := seq.toNat_lt
    rw [BankSampleWords.increment next,h.revision] at lim
    exact ⟨left,right,lim⟩
  · rintro ⟨left,right,lim⟩
    exact ⟨_,left,right,increment h.revision lim⟩

theorem proceed (layout : Layout ctx l pool) (h : Ready t ctx l pool a d f)
    (ok : room a d f) :
    ∃ u, CollectPost.post pool (ctx+160) t = .ok () u ∧
      CollectPost.Posted t u pool (ctx+160) (UInt64.ofNat (a.sequence+1)) := by
  apply CollectPost.accepted (LaneCashJournal.room layout)
  rw [CollectPost.Allowed,h.principal,h.residual]
  exact ⟨ok.1,ok.2.1,increment h.revision ok.2.2⟩

theorem failed (layout : Layout ctx l pool) (h : Ready t ctx l pool a d f)
    (no : ¬ room a d f) :
    ∃ u, CollectPost.post pool (ctx+160) t = .err 6010 u ∧ traceOf u = traceOf t :=
  CollectPost.refused (LaneCashJournal.room layout) (mt (fits h).mp no)

theorem stable (layout : Layout ctx l pool) (h : CollectPost.Posted t u pool (ctx+160) seq)
    (k : Nat) (le : k ≤ 68) : u.readU64 (l+UInt64.ofNat k) = t.readU64 (l+UInt64.ofNat k) := by
  obtain ⟨_,_,_,_,_⟩ := layout
  have a : (l+UInt64.ofNat k).toNat = l.toNat+k := u64_add_ofNat_toNat_noWrap (by omega)
  exact MemBytes.readU64_of_mem_eq (by omega) (fun j _ _ => h.keep j (by omega))

end Program.LaneCashPosting
