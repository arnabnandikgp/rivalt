import BankRiskResult

namespace Program.BankRiskSigned
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable ObserveRiskRoute BankSetupRisk
open CreateBank BankRiskBank
variable {keys : Nat → Key} {oracle : Key} {lookup : Derive}
open BankRiskDecision BankRiskResult

def Result (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (oracle : Key) (lookup : Derive) :=
  let g := accPtr p xs 0
  let dst := accPtr p xs 5
  let fee := cost s 243
  let cash := (descriptor xs 0).lamports.toNat
  let out := BankRiskResult.image s post p xs
  let d := row s p xs 2
  let m := row s p xs 3
  let st := row s p xs 4
  let input := [row s p xs 0,row s p xs 1,d,m,st,row s p xs 5,row s p xs 6]
  let output := [row s p xs 0,row s p xs 1,d,m,st,out,row s p xs 6]
  fee ≤ cash ∧ funds post g = cash - fee ∧ funds post dst = fee ∧
    funds post g + funds post dst = cash ∧ post.readU64 (dst+ABI.accDataLenOffset) = 243 ∧
    Only s post p xs ∧ post.logs = s.logs ∧
    e.clock.time.toNat < ObserveRisk.deadline e ∧ ObserveRisk.deadline e ≤ e.clock.time.toNat+3600 ∧
    Observation.dispatch e oracle lookup (Observation.arguments (message s p xs len)) input =
      some (output,[]) ∧
    ∃ b, e.derive (ObserveRisk.seeds d m) = some ((row s p xs 5).account.key,b) ∧
      out = ObserveRisk.initialized e d m st (row s p xs 5) (cap s p xs len) b

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) (oracle : Key) (lookup : Derive) (step : SvmStep Unit) :=
  match step with
  | .ok () post => Request s p xs len e keys ∧ Result s post p xs len e oracle lookup
  | .err _ _ => ¬ Request s p xs len e keys ∧ OwnerReceipt.visible s step = s

variable (h : BankRiskBank.Runtime s p xs len e keys) (tag : (message s p xs len).take 8 = riskTag)
include h tag

theorem committed (ok : ObserveSetup.entry p s = .ok () t) (oracle : Key) (lookup : Derive) :
    Result s t p xs len e oracle lookup := by
  have req := (decision h tag).mp ⟨t,ok⟩
  have shape := layout h req
  have count := shape.count
  have link := BankRiskBank.link h shape tag
  obtain ⟨u,b,w,yes,op,last⟩ := (ObserveRiskEntry.parsed link t).mp ok
  have authFrame := (ObserveAccess.authorized link.admin 6004).frame _ yes
  have call := ((h.service shape).frame _ _ _ yes op).1
  have root := (ObserveAccess.authorized link.admin 6004).iff.mp ⟨_,yes⟩
  obtain ⟨⟨ready,addr,paid⟩,alloc⟩ := CreateSingle.allocation (link.mapping u yes) op
  have tab := (context h shape).table
  have cash : funds s (slots p xs len).g = (descriptor xs 0).lamports.toNat :=
    congrArg UInt64.toNat (slot tab (i := 0) (by omega)).balance
  unfold cost at paid alloc
  rw [ObserveRiskEntry.payer link yes,cash,link.schedule u yes] at paid alloc
  obtain ⟨ms,ss⟩ := ObserveRiskEntry.sizes link yes
  have done := ObserveRiskFinish.finished (link.reads u b w yes op) ms ss alloc.zero (cap s p xs len) b
  have good := done.1 _ last
  obtain ⟨z,step,saved⟩ := done.2 good
  rw [last] at step
  cases step
  have idx : 5 < xs.length := by omega
  have sz := BankRiskResult.width (d := row s p xs 2) ms ss b (cap s p xs len) (ObserveRisk.deadline e)
  obtain ⟨keep,silent⟩ := BankRiskResult.frame tab idx authFrame call saved sz
  obtain ⟨length,imageEq⟩ := BankRiskResult.header tab idx authFrame call saved (e := e) sz alloc
  have debit := saved.payer.trans alloc.debit
  have credit := saved.credit.trans alloc.credit
  have window := Observation.boundary e.clock.time.toNat 3600 (by decide)
  have sum : funds t (slots p xs len).g + funds t (slots p xs len).dst =
      (descriptor xs 0).lamports.toNat := by rw [debit,credit,Nat.sub_add_cancel paid]
  refine ⟨paid,debit,credit,sum,length,keep,silent,window.1,window.2.1,?_,b,addr,imageEq⟩
  rw [(input h.serialized tag shape.wide).1]
  exact (ObserveRisk.host ..).mpr ⟨root,ready,good,b,addr,imageEq⟩

theorem complete (oracle : Key) (lookup : Derive) :
    Receipt s p xs len e keys oracle lookup (ObserveSetup.entry p s) := by
  cases step : ObserveSetup.entry p s with
  | ok r post =>
    cases r
    exact ⟨(decision h tag).mp ⟨post,step⟩,committed h tag step oracle lookup⟩
  | err c scratch =>
    exact ⟨(refused h tag).mpr ⟨c,scratch,step,by rw [step];rfl⟩,rfl⟩

theorem failure (body : Layout xs (receiver s p xs len) len)
    (err : ObserveSetup.entry p s = .err code t) :
    BankRiskRefusal.Refusal s (slots p xs len) e (row s p xs 0) (row s p xs 1)
      (row s p xs 2) (row s p xs 3) (row s p xs 4) (row s p xs 5) (row s p xs 6)
      (cap s p xs len) code t ∧ OwnerReceipt.visible s (ObserveSetup.entry p s) = s :=
  BankRiskRefusal.refused (BankRiskBank.link h body tag) err

end Program.BankRiskSigned
