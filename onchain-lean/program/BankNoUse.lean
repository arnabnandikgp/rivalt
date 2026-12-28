import BankOwnerUse

namespace Program.BankNoUse
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankPair BankCalls BankMandate
variable {a d : SerializedAccSpec} {r : Runtime} {m o out : Raw} {who : Key}
    {time : Int} {bit : UInt8} {seq : UInt64}

open BankOwnerUse
variable {ix : Bytes} {now : RiskWire.Clock} {x : Raw} {e : Governance.Env}

theorem denied (closed : byte m 82 = 1) : ¬ Required o m := by
  intro yes
  have := yes.2.1
  rw [closed] at this
  contradiction

variable (closed : byte m 82 = 1)
include closed

theorem owner :
    Membership.dispatch r now ix [o,m] = none ∧ Membership.dispatch r now ix [o,m,x] = none := by
  constructor
  · cases ok : Membership.dispatch r now ix [o,m] with
    | none => rfl
    | some => exact (denied closed (pair (o := o) (r := r) (now := now) (ix := ix) ((OwnerContract.dispatch_iff r now ix [o,m] _).mp ok))).elim
  · cases ok : Membership.dispatch r now ix [o,m,x] with
    | none => rfl
    | some => exact (denied closed (triple (o := o) (x := x) (r := r) (now := now) (ix := ix) ((OwnerContract.dispatch_iff r now ix [o,m,x] _).mp ok))).elim

theorem incoming {n : UInt64} {z : OwnerContract.Result} :
    ¬ OwnerContract.Sent r now o x m n z :=
  fun sent => denied closed (destination sent)

theorem newChild (market child : Raw) (sub : UInt16) :
    Creation.isolated e o m market child sub = none := by
  simp [Creation.isolated,closed,guard]

theorem registry (dom layout child account : Raw) (hash : Registry.Digest) :
    Registry.residual e dom m account = none ∧ Registry.crossRecord e m account = none ∧
    Registry.positionRecord e hash layout m child account = none := by
  have bad (mode : UInt8) : Registry.user e m mode = false := by
    simp [Registry.user,closed]
  simp [Registry.residual,Registry.crossRecord,Registry.positionRecord,bad,guard]

theorem isolated (dom child layout record ledger : Raw) :
    Venue.Release.authorized e o dom m child layout record ledger = false :=
  Bool.eq_false_iff.mpr fun ok => denied closed (BankOwnerUse.release ok)

open CashAccountsRead
variable {slots : Slots} {y : Rows} {w : Bool}

theorem direct (link : CashDirect.Linked s p xs slots r y ix w) (same : y.m = m) :
    ¬ ∃ post, Cash.entry p s = .ok () post := by
  rintro ⟨post,ok⟩
  exact denied (show byte y.m 82 = 1 by rw [same,closed]) (BankOwnerUse.direct link ok)

theorem occupied {layout : CollectPoolLocator.Layout} {b : CollectRows.Book}
    (link : WithdrawEntry.Linked layout s p xs slots b y ix) (same : y.m = m) :
    ¬ ∃ post, Cash.entry p s = .ok () post := by
  rintro ⟨post,ok⟩
  exact denied (show byte y.m 82 = 1 by rw [same,closed]) (BankOwnerUse.occupied link ok)

end Program.BankNoUse
