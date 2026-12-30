import LaneEndFrontGate

namespace Program.LaneEndExecute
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
open LaneEndFrontGate (gate release admission)
open LaneEndPostSetup (valid amount)
open LaneEndWitness (empty)
open LaneEndResponse (attempted)
variable {b m l q : Ptr}

theorem joined (first : gate p xs k t = .ok () t) :
    execute p xs n pid k t =
      (release p xs n pid >>= fun _ => LaneEndSteps.tail (ptr p xs 1)
        (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5) k) t := by
  unfold gate ptr at first
  rw [execute,LaneEndZero.execute,MakerClock.bind first]

theorem fail {code : Ptr} (first : gate p xs k t = .ok () t)
    (err : release p xs n pid t = .err code t) :
    Denied t (execute p xs n pid k) [] :=
  silent ((joined first).trans (LaneEndCounter.fail err _)) rfl

variable (h : Prefix s p len xs)
    (ctx : Context s t p len xs n pid used e find)
include h ctx

theorem positive (small : n ≤ 64) (nz : read (record s p xs 5).data 149 8 ≠ 0)
    (active : withdrawable (forecast s p xs empty) k = true) :
    Response s t p xs (execute p xs n pid k) k (witnesses s p xs e find) := by
  obtain ⟨first,shard⟩ := (admission h ctx k).mpr active
  have nonzero : fraction s p xs ≠ 0 := mt (LaneEndSigns.wordZero _ _).mp nz
  have home := shard.resolve_left (fun z => nonzero ((amount h ctx).symm.trans z))
  have same : execute p xs n pid k t = query s p xs n pid k t := by
    have equation := LaneEndStages.released (m:=accPtr p xs 3) (pid:=pid) small (valid h ctx)
      (amount h ctx) nonzero
    unfold ptr at home
    rw [ite_eq_left home] at equation
    have under {a b : SolanaM Unit} (eq : a t = b t) (f : Unit → SolanaM Unit) :
        (a >>= f) t = (b >>= f) t := by
      simp only [Bind.bind,SolanaM.bind,eq]
    rw [joined first,release,under equation]
    simp only [query,LaneEndLookup.run,GovernRole.assoc]
  exact lift same rfl (LaneEndQuery.response h ctx nz active)

omit h in
theorem noExtras (z : read (record s p xs 5).data 149 8 = 0) :
    witnesses s p xs e find = if n = 0 then some empty else none := by
  have size := LaneEndResponse.size (s:=s) (p:=p) ctx.size
  rw [witnesses,← LaneEndSelect.comparison]
  cases eq : tail s p xs with
  | nil =>
    rw [eq,List.length_nil] at size
    have zero : n = 0 := UInt64.toNat_inj.mp size.symm
    simp [LaneEndSelect.select,z,guard,zero]
  | cons a rest =>
    rw [eq,List.length_cons] at size
    have nz : n ≠ 0 := by intro val;rw [val,UInt64.toNat_zero] at size;omega
    simp [LaneEndSelect.select,z,guard,nz]

theorem extra (small : n ≤ 64) (z : read (record s p xs 5).data 149 8 = 0)
    (more : n ≠ 0) (first : gate p xs k t = .ok () t) :
    Response s t p xs (execute p xs n pid k) k (witnesses s p xs e find) := by
  rw [noExtras ctx z,ite_eq_right more]
  have frac := (amount h ctx).trans ((LaneEndSigns.wordZero _ _).mpr z)
  exact fail first (LaneEndStages.extraWithoutFraction small (valid h ctx) frac more)

theorem noneDue (z : read (record s p xs 5).data 149 8 = 0) (eq : n = 0) (k : Bool) :
    Response s t p xs (execute p xs n pid k) k (witnesses s p xs e find) := by
  subst n
  rw [noExtras ctx z,ite_eq_left rfl]
  simp only [Response]
  have space := ctx.space
  have start := setup h ctx.frame (by omega) ctx.aligned
  have im := inputs h ctx.frame
  cases plan : settle (forecast s p xs empty) k with
  | none =>
    have zero : (forecast s p xs empty).money.fraction = 0 := z
    obtain ⟨c,u,err,_,tr,_⟩ := LaneEndZero.denied start im z ctx.slots ctx.enabled ctx.live pid plan
    rw [attempted,ite_eq_right (fun ok => ok.2 zero)]
    exact silent err tr
  | some y =>
    obtain ⟨u,op,out,tr⟩ := LaneEndZero.accepted start im z ctx.slots ctx.enabled ctx.live pid plan
    have level := ctx.frame.level
    refine ⟨u,none,none,op,rfl,rfl,out.allocation,out.margin,out.book,out.position,
      by simp,by simp,?_,LaneEndOutput.events ctx.frame.trace tr⟩
    intro q high nb nm nl np _ _
    exact (out.outside q (by omega) nb nm nl np).trans (ctx.frame.keep q high)

theorem complete (k : Bool) :
    Response s t p xs (execute p xs n pid k) k (witnesses s p xs e find) := by
  by_cases active : withdrawable (forecast s p xs empty) k = true
  · have first := ((admission h ctx k).mpr active).1
    by_cases small : n ≤ 64
    · by_cases z : read (record s p xs 5).data 149 8 = 0
      · by_cases eq : n = 0
        · exact noneDue h ctx z eq k
        · exact extra h ctx small z eq first
      · exact positive h ctx small z active
    · rw [LaneEndFrontGate.surplus ctx.size small]
      exact fail first (LaneEndFrontGate.tooMany small)
  · exact LaneEndFrontGate.failed active (LaneEndFrontGate.gateRefusal h ctx active) _

end Program.LaneEndExecute
