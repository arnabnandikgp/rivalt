import LaneEndReadExtra

namespace Program.LaneEndCompare
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts GovernInput
open BankTable (descriptor record)
open AccountView (dataPtr keyPtr)
open LaneEndFrame LaneEndAdvance LaneEndTailKeys
variable {p len n pid : Ptr} {xs : List SerializedAccSpec} {i j used : Nat}
    {e : FirmRule.Env} {find : List Bytes → Option Key}

open LaneEndBankRows
open LaneEndCredit (Ledger pay limit)
open LaneEndLedger (ledger)
open LaneEndLookup (tail)
variable {atoms : Ptr} {cash row : Raw} {paid : Ledger} {v w : SvmState}

open LaneEndRule (State settle withdrawable)
open LaneEndCarryTail (base afterPayment)
open LaneEndAfterPay (Prepared Denied pending allows)
open LaneEndMoney (credit)
open LaneEndCarry (Terms amount)
variable {old : Ledger} {y : State} {k : Bool} {logs : List Bytes}
open LaneEndRowBank (Selected state rowOp due ready finish)
variable {x : State} {a c : Option Nat}
open LaneEndOutput (Completed)
open LaneEndResponse (Response witnesses forecast)
open LaneEndAfterPay (silent)
open LaneEndRowBank (fraction)
variable {op : SolanaM Unit} {z : LaneEndWitness.Extra}
open LaneEndResponse (name)
open BankTable (records)
variable {keys : Nat → Key} {ix : Bytes}
open LaneEndWitness (Extra)
open LaneEndHost (prepare outputs Request)
open LaneEndBankRead (Writes)
variable {req : Request} {op : SolanaM Unit} {post : SvmState}

def request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (k : Bool) (z : Extra) : Request :=
  ⟨record s p xs 0,record s p xs 1,record s p xs 2,record s p xs 3,record s p xs 4,record s p xs 5,
    tail s p xs,z,k⟩

def allowed (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : FirmRule.Env) :=
  permitted e (record s p xs 0) (record s p xs 1) (record s p xs 2)
    (record s p xs 3) (record s p xs 4) (record s p xs 5)

theorem attempts (ok : prepare e find ix (records s p xs) = some req)
    (no : settle (LaneEndHost.state req) req.keep = none) :
    LaneEndHost.attempted e find ix (records s p xs) =
      LaneEndResponse.attempted req.margin req.pos (LaneEndHost.state req) req.keep := by
  simp only [LaneEndHost.attempted,ok,no,LaneEndResponse.attempted,pending,
    Bool.and_eq_true,bne_iff_ne,decide_eq_true_eq,Bool.or_eq_true,beq_iff_eq]
  split
  · rename_i h
    split
    · rename_i g
      rw [ite_eq_left h.1,ite_eq_left (And.intro h.2 g)]
      cases pay (LaneEndHost.state req).money.ledger (credit (LaneEndHost.state req).money) <;> rfl
    · grind
  · grind

variable (h : Prefix s p len xs) (canonical : BankAlias.Canonical xs keys)

include h canonical
theorem prepared (tag : ix.take 8 = selector k) (access : allowed s p xs e = true)
    (find : List Bytes → Option Key) :
    prepare e find ix (records s p xs) = (witnesses s p xs e find).map (request s p xs k) := by
  have distinct := LaneEndBankRead.nodup h canonical
  have shape := LaneEndBankRead.rows (s:=s) (p:=p) h.many
  rw [shape] at distinct
  have select : (ix.take 8 == selector true) = k := by rw [tag];cases k <;> rfl
  have either : (k || ix.take 8 == selector false) = true := by rw [tag];cases k <;> rfl
  unfold allowed at access
  rw [shape]
  simp only [prepare,select,either,guard,distinct,access,ite_true,Option.bind_eq_bind]
  cases hit : LaneEndWitness.read e find (record s p xs 3) (record s p xs 5) (tail s p xs) <;>
    rw [witnesses,hit] <;> rfl

theorem readback (choice : witnesses s p xs e find = some z)
    (ok : settle (forecast s p xs z) k = some y)
    (r : a.map (name s p xs) = z.residual) (l : c.map (name s p xs) = z.cash)
    (out : Completed s post p xs a c (forecast s p xs z) y) :
    outputs (request s p xs k z) y = records post p xs := by
  rw [LaneEndBankRead.fixed h out,LaneEndReadExtra.all h canonical choice ok r l out]
  rfl

end Program.LaneEndCompare
