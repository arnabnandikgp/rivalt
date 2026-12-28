import FundConfig
import FundSampleRoute

namespace Program.FundSampleWire
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck FundSampleAdmission FundSampleRoute

def Host (e : Env) (ix : Bytes) (y : Rows) (post : Raw) (log : Bytes) :=
  FundingWire.dispatch e ix (rows y y.x) = some (rows y post,[log])

theorem host {ix : Bytes} (head : ix.take 8 = tag) (size : ix.length = 168)
    (e : Env) (y : Rows) (cfg : FundConfig.Valid y.f) (post : Raw) (log : Bytes) :
    Host e ix y post log ↔ Allowed e y ∧ role e y.d y.b = true ∧ FundContext.Ready y.a y.f y.x ∧
      FundingWire.sample e y.r y.m y.st y.b y.a y.f y.x ix = some (post,log) := by
  unfold FundConfig.Valid at cfg
  simp [Host,rows,FundingWire.dispatch,head,tag,size,guard,Option.bind_eq_some_iff,Prod.exists,
    Allowed,FundAccounts.Allowed,FundingWire.context,FundContext.Ready,cfg,and_assoc]
  grind

theorem unique {ix : Bytes} {e : Env} {y : Rows} {a b : Raw} {log event : Bytes}
    (h : Host e ix y a log) (k : Host e ix y b event) : a = b ∧ log = event := by
  have eq := Option.some.inj (h.symm.trans k)
  simpa [rows] using eq

end Program.FundSampleWire
