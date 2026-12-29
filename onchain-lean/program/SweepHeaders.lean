import WithdrawBuffers

namespace Program.SweepHeaders
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd CollectPayPaid CashAccountsRead CashEntry
open CollectFunding CollectPoolLocator WithdrawBuffers
variable {s t u base : SvmState} {ctx a r l cur : Ptr} {e : Env} {dir : RiskWire.Directory} {c : Context}
    {st out : Cross.Stage} {keys : RiskWire.Keys} {i total prior : Nat}
    {x : Row} {xs rows : List Row} {f : Custody.State} {d : Layout} {p : Slots} {b : Book}
    {entries : List Raw} {used : List Key}

open CollectSearch CollectTable

def SafeList (d : Layout) (p : Slots) (cur : Ptr) : List Raw → Prop
  | [] => True
  | a :: rest => Safe d p cur 88 ∧ SafeList d p (following cur a) rest

theorem rewriteTable (fr : CollectPoolSweep.Frame d s t (mp p) (lp p))
    (safe : SafeList d p cur entries) (old : Table s cur entries)
    (sizes : Sized d entries) (change : Raw → Raw)
    (fixed : ∀ a, (change a).account = a.account ∧ (change a).executable = a.executable)
    (newSize : Sized d (entries.map change))
    (loc : Located d.ptr cur (entries.map change)) (im : Data d t (entries.map change)) :
    SafeList d p cur (entries.map change) ∧ Table t cur (entries.map change) := by
  induction entries generalizing cur with
  | nil => exact ⟨trivial,trivial⟩
  | cons a rest ih =>
    have one := sizes a (by simp)
    have two := newSize (change a) (by simp)
    rw [(fixed a).1] at two
    have len := two.symm.trans one
    have eq : following cur (change a) = following cur a := by simp only [following,len]
    rw [List.map_cons] at newSize loc im ⊢
    have after := im (change a) (by simp)
    rw [loc.1] at after
    have frame : CollectPoolSweep.Frame d (input s) (input t) (mp p) (lp p) :=
      fun j h => fr j h
    have main := WithdrawBuffers.image frame (by exact Nat.le_refl _) safe.1 old.1
      (fixed a).1 len (fixed a).2 ⟨after.fits,after.data⟩
    have next := loc.2
    rw [eq] at next
    obtain ⟨ok,tab⟩ := ih safe.2 old.2.2
      (fun z hz => sizes z (List.mem_cons_of_mem _ hz))
      (fun z hz => newSize z (List.mem_cons_of_mem _ hz)) next
      (fun z hz => im z (List.mem_cons_of_mem _ hz))
    exact ⟨⟨safe.1,by rw [eq];exact ok⟩,main,old.2.1,by rw [eq];exact tab⟩

end Program.SweepHeaders
