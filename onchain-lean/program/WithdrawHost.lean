import WithdrawBuffers

namespace Program.WithdrawHost
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents
open CashAccountsRead CashEntry CashDecoded CashPlan CashRoute CashReturn CashEffects
open CollectRows CollectBefore CollectPortfolioEnd CollectFundsEnd CollectPoolLocator

/-! Use the original host dispatcher, including its direct-versus-
occupied choice. No decoded admission result is assumed. -/
def report (src : Rows) (b : Book) (ix : Bytes) (slot : Ptr) :=
  Cross.dispatch b.e.runtime b.dir b.e.clock ix (rows src ++ b.xs) (CashHost.host slot)

def Valid (src : Rows) (b : Book) (ix : Bytes) (bal : Balances) (out : Cross.Stage) (endBal : Balances) :=
  Records src ∧ CollectPrepare.prepare b (input src ix true) = some (bal,out) ∧
    CashAccounts.authorized b.e.runtime (context src) ∧ CashEntry.effects bal endBal (amount ix) true

def success (src : Rows) (out : Cross.Stage) (n slot : Ptr) (endBal : Balances) : Cross.Result :=
  ⟨CashWire.apply ((rows src).set 2 out.margin) endBal ++ out.remaining,
   some (CashEntry.request (context src) n true),out.logs ++ [CashHost.log src n slot true endBal]⟩

variable {src : Rows} {b : Book} {ix : Bytes} {slot n z : Ptr} {bal endBal : Balances}
    {out : Cross.Stage} {r : Runtime} {c : Context}

theorem route (req : CashDecoded.request ix true) (occupied : ¬ Clear src.m) (b : Book) (slot : Ptr) :
    report src b ix slot =
      Cross.run b.e.runtime b.dir b.e.clock ix (rows src ++ b.xs) (CashHost.host slot) := by
  have fail : CashWire.parse ix (rows src) = none := by
    cases eq : CashWire.parse ix (rows src) with
    | none => rfl
    | some q => exact False.elim (occupied (((CashDecoded.parse req src true q).mp eq).2.1 rfl))
  rw [report,Cross.dispatch,show (rows src ++ b.xs).take 9 = rows src by rfl,fail]

theorem outcome :
    CashEntry.execute r c bal n true (CashHost.host slot bal) = some (endBal,z) ↔
      CashAccounts.authorized r c ∧ CashEntry.effects bal endBal n true ∧ z = slot := by
  rw [CashEntry.execute_iff (by rfl)]
  change (_ ∧ _ ∧ some slot = some z) ↔ _
  simp [eq_comm]

theorem accepted (req : CashDecoded.request ix true) (occupied : ¬ Clear src.m)
    (margin : b.m = src.m) (ok : (report src b ix slot).events ≠ []) :
    ∃ bal out endBal, Valid src b ix bal out endBal := by
  rw [route req occupied] at ok
  obtain ⟨q,m,bal,out,endBal,z,parse,atM,prep,done,_⟩ := Cross.successful ok
  rw [show (rows src ++ b.xs).take 9 = rows src by rfl] at parse atM
  obtain ⟨rec,_,rfl⟩ := (CashDecoded.parse req src false q).mp parse
  change some src.m = some m at atM
  cases atM
  obtain ⟨auth,effects,_⟩ := outcome.mp done
  refine ⟨bal,out,endBal,rec,?_,auth,effects⟩
  rw [CollectPrepare.prepare,margin]
  exact prep

theorem output (req : CashDecoded.request ix true) (occupied : ¬ Clear src.m)
    (margin : b.m = src.m) (ok : Valid src b ix bal out endBal) (slot : Ptr) :
    report src b ix slot = success src out (amount ix) slot endBal := by
  obtain ⟨rec,prep,auth,effects⟩ := ok
  have parse := (CashDecoded.parse req src false _).mpr ⟨rec,by simp,rfl⟩
  have done := (outcome (slot := slot) (z := slot)).mpr ⟨auth,effects,rfl⟩
  have ready : (Custody.plan bal.funds (amount ix) true).isSome = true := by
    rw [Custody.plan_iff.mpr ⟨effects.1,effects.2.1,effects.2.2.1⟩];rfl
  rw [CollectPrepare.prepare,margin] at prep
  rw [route req occupied]
  simp only [Cross.run,Id.run,pure,show (rows src ++ b.xs).take 9 = rows src by rfl,
    show (rows src ++ b.xs).drop 9 = b.xs by rfl,parse,show (rows src)[2]? = some src.m by rfl,prep]
  simp only [input,ready,ite_true,done]
  rfl

theorem executed (y : Rows) :
    Finished y n true slot endBal ↔ CashEntry.effects (balances y) endBal n true := by
  unfold Finished
  rw [CashEntry.finish_iff]
  simp only [CashEntry.effects,CashEntry.token_iff]
  grind

end Program.WithdrawHost
