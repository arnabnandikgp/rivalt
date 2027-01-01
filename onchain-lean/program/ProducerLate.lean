import ProducerApproval

namespace Program.ProducerLate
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

def Roles (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (rt : FirmWriteRule.Runtime) :=
  FirmWriteRule.permission rt.env (row s p xs 0) (row s p xs 2) = true ∧
    ProducerRegistration.domain rt (row s p xs 3) = true

def Checks (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (rt : FirmWriteRule.Runtime) :=
  Roles s p xs rt ∧ 44 ≤ len.toNat ∧ xs.length = 9 ∧ Approved s p xs len

def auth (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  FirmEnroll.protocol (gov p xs) (cfg p xs) (program p xs len)
  ProducerEnroll.domain (dom p xs) (program p xs len)

theorem parts : late p len xs = (auth p len xs >>= fun _ =>
    (gateApproval p len xs >>= fun _ => verify p xs)) := by
  rw [ProducerApproval.parts]
  simp only [auth,GovernRole.assoc]

include h a b

theorem scope : Scope s u p xs :=
  together (h.first t mb a).1 (h.second t u mb rb a b).1

theorem space (fr : Frame u v 160) : ProducerSlice.Space v := by
  obtain ⟨room,aligned⟩ := (h.second t u mb rb a b).2
  have sp := fr.level
  refine ⟨by omega,?_⟩
  unfold ProducerSlice.base
  rw [u64_sub_toNat_noWrap (by change 48 ≤ v.stackSp.toNat;omega),
    show (48 : Ptr).toNat = 48 by rfl]
  omega

include many front

theorem roles : Spec u (auth p len xs u) 160 (Roles s p xs (runtime s env addr)) := by
  have tab := h.initial.tab
  have fr := scope h a b
  have room := (h.second _ _ _ _ a b).2.1
  have g := (retained tab many (i := 0) (by omega) (by decide) (by decide) (by decide) fr).1
  have c := (retained tab many (i := 2) (by omega) (by decide) (by decide) (by decide) fr).1
  have d := (retained tab many (i := 3) (by omega) (by decide) (by decide) (by decide) fr).1
  have first := FirmEnrollProtocol.spec (gov := row s p xs 0) (e := (runtime s env addr).env)
    g.info.address c.toImage front.2.2.2.2.2.1 (by omega) (h.protocol _ _ _ _ a b)
  exact combine first fun v ok next =>
    ProducerDomain.spec (rt := runtime s env addr) (MakerHeader.later d.toImage next)
      front.2.2.2.2.2.2 (by have := next.level;omega) (h.domain t u v mb rb a b ok)

theorem spec : Spec u (late p len xs u) 208 (Checks s p xs len (runtime s env addr)) := by
  rw [parts]
  apply GovernCheck.change (combine (roles h many front a b) fun v _ fr =>
    ProducerApproval.checked h.initial.tab many (later (scope h a b) fr) (space h a b fr))
  simp only [Checks,and_assoc]

theorem silent : observed (late p len xs u) = traceOf u := by
  have same : BankTrace.Silent (auth p len xs) :=
    BankTrace.bind (FirmEnrollProtocol.quiet _ _ _) fun _ => ProducerDomain.quiet _ _
  rw [parts]
  have early := same u
  cases step : auth p len xs u with
  | err c v =>
    rw [step] at early
    simp only [Bind.bind,SolanaM.bind,step]
    exact early
  | ok a' v =>
    cases a'
    have fr := (roles h many front a b).frame v step
    rw [MakerClock.bind step]
    exact (ProducerApproval.silent h.initial.tab many (later (scope h a b) fr)
      (space h a b fr)).trans fr.trace

end Program.ProducerLate
