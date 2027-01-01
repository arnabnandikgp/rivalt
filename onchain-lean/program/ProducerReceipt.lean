import ProducerProjection

namespace Program.ProducerReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}
open ProducerRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open ProducerPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}
open ProducerFront (Prepared)
open ProducerServices (Services balance)
open ProducerScope (Scope Away retained together later)
open ProducerApproval (gateApproval verify Approved)
variable (h : Services s p len xs env addr) (many : 9 ≤ xs.length)
    (front : Prepared s p xs len env addr)
    (a : openMargin p len xs s = .ok mb t) (b : openReg p len xs t = .ok rb u)
open ProducerLayout (marginImage registrationImage)
variable (ok : late p len xs u = .ok () v) (saved : finish p xs mb rb v = .ok () post)
open CreateBank (cost Allocated)
open ProducerRegistration (allocated firstCall bothCalls attempts funded)
open ProducerLate (Checks)
open ProducerLedger (slots balances result ledger Written)
open ProducerDecision (Plan Allows requests fees)
open ProducerProjection (prediction remainder)
variable {err : Ptr}

structure Input (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) : Prop where
  wire : ValidSerializedInput s p xs len
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  services : 9 ≤ xs.length → Select s p len xs → Services s p len xs env addr

def Failure (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len err : Ptr) :=
  ((xs.length < 9 ∨ ¬Select s p len xs) ∧ post = s) ∨
  (9 ≤ xs.length ∧ Select s p len xs ∧
    ((gate p len xs s = .err err post ∧ traceOf post = traceOf s) ∨
      (gate p len xs s = .ok () s ∧
        (openMargin p len xs s = .err err post ∨
          ∃ t k, openMargin p len xs s = .ok k t ∧ t.logs = s.logs ∧
            (openReg p len xs t = .err err post ∨
              ∃ u b, openReg p len xs t = .ok b u ∧ u.logs = s.logs ∧
                late p len xs u = .err err post ∧ traceOf post = traceOf u)))))

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) : SvmStep Unit → Prop
  | .ok _ post => ∃ mb rb, Plan s p xs len env addr mb rb ∧
      Written s post p xs len (runtime s env addr) mb rb
  | .err err post => ¬Allows s p xs len env addr ∧ Failure s post p xs len err ∧
      OwnerReceipt.visible s (.err err post) = s

theorem silent (p len : Ptr) (xs : List SerializedAccSpec) : BankTrace.Silent (gate p len xs) := by
  unfold gate
  apply BankTrace.bind
  · unfold ProducerEnroll.originals
    exact BankTrace.bind (BankTrace.original _ _) fun _ =>
      BankTrace.bind (BankTrace.original _ _) fun _ =>
      BankTrace.bind (BankTrace.original _ _) fun _ =>
      BankTrace.bind (BankTrace.original _ _) fun _ =>
      BankTrace.bind (BankTrace.original _ _) fun _ =>
      BankTrace.bind (BankTrace.original _ _) fun _ => BankTrace.original _ _
  intro _
  exact BankTrace.bind (BankTrace.signature _ _) fun _ =>
    BankTrace.bind (BankTrace.signature _ _) fun _ =>
    BankTrace.bind (BankTrace.writable _ _) fun _ =>
    BankTrace.bind (FirmPermitHeader.quiet _ _ _ _) fun _ => FirmPermitHeader.quiet _ _ _ _

variable (tag : Select s p len xs)
include h many tag

theorem success (step : ProducerEnroll.entry p s = .ok () post) :
    ∃ mb rb, Plan s p xs len env addr mb rb ∧ Written s post p xs len (runtime s env addr) mb rb := by
  rw [ProducerRoute.dispatch h.initial.tab.wire h.initial.tab.below many tag] at step
  simp only [ProducerRoute.run,bind_ok_iff,OwnerContext.one] at step
  obtain ⟨x,gate,mb,t,a,rb,u,b,v,ok,saved⟩ := step
  obtain ⟨ready,eq⟩ := (ProducerFront.check (addr := addr) h.initial many tag x).mp gate
  subst x
  exact ⟨mb,rb,(ProducerDecision.plan h many tag).mpr ⟨t,u,v,gate,a,b,ok⟩,
    ProducerLedger.readback h many ready a b ok saved⟩

theorem failure (step : ProducerEnroll.entry p s = .err err post) : Failure s post p xs len err := by
  rw [ProducerRoute.dispatch h.initial.tab.wire h.initial.tab.below many tag,ProducerRoute.run] at step
  refine .inr ⟨many,tag,?_⟩
  cases gateStep : gate p len xs s with
  | err c x =>
    have same := silent p len xs s
    rw [gateStep] at same
    simp only [Bind.bind,SolanaM.bind,gateStep,SvmStep.err.injEq] at step
    obtain ⟨rfl,rfl⟩ := step
    exact .inl ⟨rfl,same⟩
  | ok val x =>
    cases val
    obtain ⟨ready,eq⟩ := (ProducerFront.check (addr := addr) h.initial many tag x).mp gateStep
    subst x
    rw [MakerClock.bind gateStep] at step
    refine .inr ⟨rfl,?_⟩
    cases a : openMargin p len xs s with
    | err c x =>
      simp only [Bind.bind,SolanaM.bind,a,SvmStep.err.injEq] at step
      obtain ⟨rfl,rfl⟩ := step
      exact .inl rfl
    | ok k t =>
      rw [MakerClock.bind a] at step
      have logs := (h.first t k a).1.logs
      refine .inr ⟨t,k,rfl,logs,?_⟩
      cases b : openReg p len xs t with
      | err c x =>
        simp only [Bind.bind,SolanaM.bind,b,SvmStep.err.injEq] at step
        obtain ⟨rfl,rfl⟩ := step
        exact .inl rfl
      | ok j u =>
        rw [MakerClock.bind b] at step
        refine .inr ⟨u,j,rfl,(h.second t u k j a b).1.logs.trans logs,?_⟩
        cases check : late p len xs u with
        | err c x =>
          have same := ProducerLate.silent h many ready a b
          rw [check] at same
          simp only [Bind.bind,SolanaM.bind,check,SvmStep.err.injEq] at step
          obtain ⟨rfl,rfl⟩ := step
          exact ⟨rfl,same⟩
        | ok val v =>
          cases val
          obtain ⟨w,hit,_⟩ := ProducerLayout.finishable h many ready a b check
          rw [MakerClock.bind check,hit] at step
          contradiction

end Program.ProducerReceipt
