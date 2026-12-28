import ReleaseCollectCheck

namespace Program.ReleaseReorder
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseSlot ReleaseRoute ReleaseBranch TickPath
variable {s t u v y : SvmState} {ctx n left right seq rev : Ptr} {o m p l pool ledger : Raw} {x : Row}
    {b : Slots} {z : Plan} {mode : Mode} {keys : RiskWire.Keys} {out : Cross.Stage}
    {change : Venue.Tick.Change} {a dest : Site} {cap : Ptr}

/-! The initial mask tracks the exact keys migration will return.
Moving between two offsets on one page still counts that key twice
in the host list. There is only one physical bit. -/
def names : Mode → List Key
  | .indexed a dest _ => if a.loc = dest.loc then [a.raw.account.key]
    else [a.raw.account.key,dest.raw.account.key]
  | .inactive => []

def different (k : Key) : Mode → Prop
  | .indexed a dest _ => k ≠ a.raw.account.key ∧ k ≠ dest.raw.account.key
  | .inactive => True

def initial (z : Plan) (mode : Mode) (m : Raw) : Cross.Stage := ⟨m,z.xs,names mode,[]⟩
def migrated (change : Venue.Tick.Change) (m : Raw) : Cross.Stage := ⟨m,change.pages,change.used,[]⟩

theorem order (input : mode.Input s b ctx z) (disjoint : different keys.settlement mode)
    (ok : z.migration = some change) :
    change.used = names mode ∧
    RiskWire.lookup change.pages keys.settlement = RiskWire.lookup z.xs keys.settlement := by
  cases mode with
  | inactive =>
    have h : ReleaseInactive.Input s ctx (AccountView.dataPtr b.record)
        z.domain z.layout z.record z.x z.y z.orders := input
    rw [Option.some.inj (ok.symm.trans (TickRule.inactive h.link h.pending h.flat z.e z.xs))]
    exact ⟨rfl,rfl⟩
  | indexed a dest cap =>
    obtain ⟨ord,old,new,_,_,h⟩ := input
    rw [Plan.migration,ord,old,new] at ok
    have pair := h.migrate.program.pair.pages
    obtain ⟨c,d,_,rfl⟩ := (TickAgreement.host h.migrate.context pair).mp ok
    exact ⟨by by_cases eq : a.loc = dest.loc <;> simp [TickRule.change,names,eq],
      TickProjection.other pair z.xs c d _ disjoint.1 disjoint.2⟩

end Program.ReleaseReorder
