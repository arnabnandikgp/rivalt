import LaneEndPostSetup

namespace Program.LaneEndQuery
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
open LaneEndPostSetup (Context execute query)
open LaneEndResponse (lift decideRows)
variable {v' : SvmState}

variable (h : Prefix s p len xs)
    (ctx : Context s t p len xs n pid used e find)
include h ctx

variable (nz : read (record s p xs 5).data 149 8 ≠ 0)
    (active : withdrawable (forecast s p xs LaneEndWitness.empty) k = true)

include nz

theorem missing (no : LaneEndLookup.request e find (record s p xs 3) (tail s p xs) = none)
    (k : Bool) :
    Response s t p xs (query s p xs n pid k) k (witnesses s p xs e find) := by
  obtain ⟨c,u,err,tr,_⟩ := (LaneEndLookup.refused (LaneEndPostSetup.owner h ctx)).mp no
  rw [decideRows nz ctx.size,no]
  change Denied t (query s p xs n pid k) []
  refine silent (code:=c) (t:=u) ?_ tr
  rw [query,LaneEndCounter.fail err]

variable (yes : LaneEndLookup.request e find (record s p xs 3) (tail s p xs) = some (record s p xs i))
    (lo : 5 < i) (hi : i < xs.length)
    (fr : GovernInput.Frame t u 128) (im : At u (ptr p xs i) 100 (record s p xs i))

include im yes
omit h in
theorem invalid (bad : ¬ read (record s p xs i).data 76 16 < LaneEndCredit.unit) (k : Bool) :
    Response s u p xs (rowOp s p xs i n pid k) k (witnesses s p xs e find) := by
  rw [decideRows nz ctx.size,yes]
  simp only [ite_eq_right bad]
  change Denied u (rowOp s p xs i n pid k) []
  refine silent (t:=u) (code:=6013) ?_ rfl
  rw [rowOp,LaneEndStages.priorStep im,ite_eq_right bad]

include fr lo hi active
theorem checked :
    Response s u p xs (rowOp s p xs i n pid k) k (witnesses s p xs e find) := by
  by_cases valid : read (record s p xs i).data 76 16 < LaneEndCredit.unit
  · have level := fr.level
    have space := ctx.space
    have aligned := ctx.aligned
    have selected : Selected s u p xs i (used+128) :=
      ⟨GovernInput.compose ctx.frame fr,lo,hi,im.size,valid,nz,by omega,by omega,ctx.live⟩
    exact LaneEndResponse.response h selected (LaneEndPostSetup.ledgerContext h ctx fr) yes active
  · exact invalid ctx nz yes im valid k

omit fr lo hi im yes in
theorem response :
    Response s t p xs (query s p xs n pid k) k (witnesses s p xs e find) := by
  cases wanted : LaneEndLookup.request e find (record s p xs 3) (tail s p xs) with
  | none => exact missing h ctx nz wanted k
  | some r =>
    obtain ⟨a,v,low,high,rfl,run,frame,addr,view⟩ :=
      LaneEndLookup.selected (LaneEndPostSetup.owner h ctx) wanted
    have eq : query s p xs n pid k t = rowOp s p xs a n pid k v := by
      rw [query,MakerClock.bind run,MakerClock.bind addr]
    exact lift eq frame.trace (checked h ctx nz active wanted low high frame view)

end Program.LaneEndQuery
