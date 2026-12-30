import LaneEndSeenCash

namespace Program.LaneEndBeforeLog
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts GovernInput
open BankTable (descriptor record)
open AccountView (dataPtr keyPtr)
variable {m p l q r f pid a d n len prior atoms : Ptr} {id : Key}
    {xs : List SerializedAccSpec} {i j used : Nat} {k : Bool}
    {e : FirmRule.Env} {find : List Bytes → Option Key}
open LaneEndProbe (Failed readonly)
open LaneEndAliasSeek (Hit)
open LaneEndBankRows (ptr)
variable {v w : SvmState} {sz : Nat} {op : SolanaM Unit}
open LaneEndSeen (Search Seen margin later seen address)
open LaneEndLedgerView (first last)
open LaneEndCashFind (buf)
open LaneEndCarry (amount count finalize)
open LaneEndStages (rowStep payIfDue)
open LaneEndCounter (fail)
open BankTrace (Silent)

theorem quietCredit (m l atoms : Ptr) : Silent (LaneEndPay.credit m l atoms) := by
  unfold LaneEndPay.credit
  repeat' first
    | exact BankQuiet.bump _ _
    | exact BankTrace.require _ _
    | (refine BankTrace.bind ?_ ?_)
    | (intro s;rfl)
    | intro _

theorem quietUpdate (q r rest : Ptr) : Silent (LaneEndResidualWrites.update q r rest) := by
  unfold LaneEndResidualWrites.update
  apply BankTrace.bind (BankQuiet.bump _ _)
  intro
  exact BankTrace.bind (fun _ => rfl) (fun _ _ => rfl)

theorem stopped (bad : count n (amount f prior) ≠ true) (s : SvmState) (m q r : Ptr) :
    Failed s (finalize m q r f prior n) := by
  have quiet := quietUpdate (dataPtr q) r (LaneEndCarry.remainder f prior) s
  unfold finalize
  cases step : LaneEndResidualWrites.update (dataPtr q) r (LaneEndCarry.remainder f prior) s with
  | err c t =>
    rw [step] at quiet
    exact ⟨c,t,fail step _,quiet⟩
  | ok v t =>
    cases v
    rw [step] at quiet
    refine ⟨6028,t,?_,quiet⟩
    rw [MakerClock.bind step,Bool.eq_false_iff.mpr bad]
    rfl

theorem positiveFailure (pos : atoms > 0)
    (no : Failed t (LaneEndLedgerView.run p xs n (dataPtr m) pid)) :
    Failed t (payIfDue m (accPtr p xs 5) n pid atoms) := by
  obtain ⟨c,v,err,tr⟩ := no
  unfold LaneEndLedgerView.run at err
  exact ⟨c,v,by rw [payIfDue,ite_eq_left pos,fail err],tr⟩

theorem quiet (pos : atoms > 0)
    (call : LaneEndLedgerView.run p xs n (dataPtr m) pid t = .ok l u)
    (fr : Frame t u 96) :
    observed (payIfDue m (accPtr p xs 5) n pid atoms t) = traceOf t := by
  unfold LaneEndLedgerView.run at call
  rw [payIfDue,ite_eq_left pos,MakerClock.bind call]
  rcases readonly (address l 76) u with ⟨_,err⟩|⟨addr,ok⟩
  · rw [fail err]
    exact fr.trace
  · rw [MakerClock.bind ok]
    exact (quietCredit _ _ _ u).trans fr.trace

theorem noLog (bad : count n (amount f prior) ≠ true)
    (tr : observed (payIfDue m q n pid (amount f prior) t) = traceOf t) :
    Failed t (payIfDue m q n pid (amount f prior) >>= fun _ => finalize m q r f prior n) := by
  cases step : payIfDue m q n pid (amount f prior) t with
  | err c v =>
    rw [step] at tr
    exact ⟨c,v,fail step _,tr⟩
  | ok a v =>
    rw [step] at tr
    obtain ⟨c,w,no,same⟩ := stopped bad v m q r
    exact ⟨c,w,by rw [MakerClock.bind step,no],same.trans tr⟩

variable (ctx : Search s t p len n pid xs used e)
include ctx
variable (seen : Seen s p xs 100) (alias : ¬ BankOriginal.Unique xs)
include seen alias

theorem one : n ≠ 1 := by
  obtain ⟨_,_,hit,_⟩ := seen
  intro eq
  have size := ctx.size
  rw [eq] at size
  exact alias (LaneEndUnique.one ctx.fixed size.symm hit)

theorem three (dom : Seen s p xs 82) (cash : Seen s p xs 76) : n ≠ 3 := by
  obtain ⟨_,_,a,ra⟩ := seen
  obtain ⟨_,_,d,rd⟩ := dom
  obtain ⟨_,_,l,rl⟩ := cash
  intro eq
  have size := ctx.size
  rw [eq] at size
  exact alias (LaneEndUnique.byWidth ctx.fixed size.symm a d l ra rd rl)

theorem finalization (room : 96 ≤ t.stackSp.toNat) (f prior r : Ptr) :
    Failed t (payIfDue (accPtr p xs 3) (accPtr p xs 5) n pid (amount f prior) >>= fun _ =>
      finalize (accPtr p xs 3) (accPtr p xs 5) r f prior n) := by
  by_cases pos : amount f prior > 0
  · rcases LaneEndSeenCash.ledger ctx room with missing|⟨l,u,call,fr,dom,cash⟩
    · obtain ⟨c,v,no,tr⟩ := positiveFailure pos missing
      exact ⟨c,v,fail no _,tr⟩
    · have nz : ¬(amount f prior == 0) = true := by
        intro yes
        rw [beq_iff_eq.mp yes] at pos
        exact (by decide : ¬(0:Ptr) > 0) pos
      refine noLog ?_ (quiet pos call fr)
      rw [count,ite_eq_right nz,ne_eq,beq_iff_eq]
      exact three ctx seen alias dom cash
  · have zero : amount f prior = 0 := by
      change ¬ (0:Ptr) < _ at pos
      rw [UInt64.lt_iff_toNat_lt,UInt64.toNat_zero] at pos
      rw [← UInt64.toNat_inj,UInt64.toNat_zero];omega
    apply noLog
    · rw [count,zero,ite_eq_left (beq_self_eq_true _),ne_eq,beq_iff_eq]
      exact one ctx seen alias
    · rw [LaneEndStages.skipPayment (by rw [zero];rfl)]
      rfl

theorem row (room : 96 ≤ t.stackSp.toNat) (f r : Ptr) :
    Failed t (rowStep (accPtr p xs 3) (accPtr p xs 5) r f n pid) := by
  have low : loadU64 r 76 t = .ok (t.readU64 (r+76)) t := rfl
  have high : loadU64 r 84 t = .ok (t.readU64 (r+84)) t := rfl
  unfold rowStep
  cases test : (t.readU64 (r+84) == 0 && t.readU64 (r+76) < 1000000000000) with
  | false =>
    refine ⟨6013,t,?_,rfl⟩
    rw [MakerClock.bind low,MakerClock.bind high,test]
    rfl
  | true =>
    obtain ⟨c,v,err,tr⟩ := finalization ctx seen alias room f (t.readU64 (r+76)) r
    have ok : SolanaM.require true 6013 t = .ok () t := rfl
    refine ⟨c,v,?_,tr⟩
    rw [MakerClock.bind low,MakerClock.bind high,test,MakerClock.bind ok]
    exact err

end Program.LaneEndBeforeLog
