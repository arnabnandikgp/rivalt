import FundFinalRoute

namespace Program.FundFinalWire
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck FundFinalAdmission FundFinalRoute

def Host (e : Env) (ix : Bytes) (y : Rows) (out : FundingWire.Final) :=
  FundingWire.dispatch e ix [y.d,y.m,y.a,y.f,y.x] =
    some ([y.d,y.m,out.risk,out.fund,out.accumulator],[out.event])

def Valid (e : Env) (ix : Bytes) (y : Rows) :=
  FundFinish.Valid e.clock y.a y.f y.x (Wire.read ix 8 8)

abbrev output (e : Env) (y : Rows) := FundFinish.output e.clock y.m y.a y.f y.x

theorem host {ix : Bytes} (head : ix.take 8 = tag) (size : ix.length = 16)
    (e : Env) (y : Rows) (cfg : FundConfig.Valid y.f) (out : FundingWire.Final) :
    Host e ix y out ↔ Allowed e y ∧ Valid e ix y ∧ output e y = out := by
  unfold Valid output
  rw [← FundFinish.host cfg]
  unfold FundConfig.Valid at cfg
  have same (z : FundingWire.Final) :
      (z.risk = out.risk ∧ z.fund = out.fund ∧ z.accumulator = out.accumulator ∧
        z.event = out.event) ↔ z = out := by
    cases z;cases out;simp
  simp [Host,FundingWire.dispatch,head,tag,size,guard,Option.bind_eq_some_iff,
    Allowed,FundAccounts.Allowed,FundingWire.context,FundContext.Ready,cfg,and_assoc,same]
  grind

end Program.FundFinalWire
