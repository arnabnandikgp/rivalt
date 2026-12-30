import LaneCashMemberFrame

namespace Program.LaneCashMask
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPlan (Plan journal)
open CollectSequence (bind refused)
open LaneEndField (same)
open CollectView (View)
variable {s : SvmState} {ctx ip r layout extra : Ptr} {a : Accounts} {rows : List Raw} {plan : Plan}
    {used : List Key}

def check (ctx extra : Ptr) : SolanaM Unit := do
  Collect.finish ctx
  SolanaM.require (extra == 0) 6028

theorem projected (plan : Plan) (rows : List Raw) (used : List Key) :
    Cross.accountSet (journal plan rows) used = Cross.accountSet rows used := by
  have table := LaneCashView.names plan rows
  apply Bool.eq_iff_iff.mpr
  rw [Cross.exactSet,Cross.exactSet,table]
  have same (xs : List Raw) (k : Key) :
      (∃ a ∈ xs, a.account.key = k) ↔ k ∈ xs.map (·.account.key) := List.mem_map.symm
  simp only [same,table]

theorem complete (view : View s ctx (journal plan rows) used) (extra : Ptr) :
    check ctx extra s =
      if Cross.accountSet rows used = true ∧ extra = 0 then .ok () s else .err 6028 s := by
  have test := CollectMask.complete view.size view.cap view.distinct view.known view.tracked s
  rw [projected,and_iff_left rfl] at test
  have exactMask : Cross.accountSet rows used = true ↔
      s.readU64 (ctx+32) = CollectMask.mask (s.readU64 (ctx+24)) := by
    have bound : (s.readU64 (ctx+24)).toNat ≤ 64 := view.size ▸ view.cap
    rw [← test,CollectMask.checked _ _ bound,
      ← CollectMask.allBits _ _ bound,and_iff_left rfl]
  have op : Collect.finish ctx s =
      SolanaM.require (s.readU64 (ctx+32) == CollectMask.mask (s.readU64 (ctx+24))) 6028 s := rfl
  by_cases good : Cross.accountSet rows used = true
  · rw [check,bind (show Collect.finish ctx s = .ok () s from test.mpr good)]
    by_cases eq : extra = 0
    · rw [ite_eq_left ⟨good,eq⟩,eq];rfl
    · rw [ite_eq_right (fun h => eq h.2)]
      simp only [SolanaM.require,beq_iff_eq,ite_eq_right eq];rfl
  · have diff := mt exactMask.mpr good
    rw [ite_eq_right (fun h => good h.1)]
    have no : Collect.finish ctx s = .err 6028 s := by
      rw [op,Bool.eq_false_iff.mpr (mt beq_iff_eq.mp diff)];rfl
    exact refused no _

def finish (ctx layout r : Ptr) : SolanaM Unit := do
  Tick.migrate ctx layout r
  Owner.bump r 108
  Release.changed ctx r

theorem parts (ctx layout r ip extra : Ptr) (s : SvmState) :
    LaneCash.migrate ctx layout r ip extra s = (do
      Tick.after ctx r ip layout (s.readU64 (ip+45))
      check ctx extra
      finish ctx layout r : SolanaM Unit) s := by
  rw [LaneCash.migrate,bind (show loadU64 ip 45 s = .ok (s.readU64 (ip+45)) s by rfl)]
  simp only [check,finish,GovernRole.assoc]

end Program.LaneCashMask
