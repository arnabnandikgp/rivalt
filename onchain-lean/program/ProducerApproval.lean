import ProducerScope

namespace Program.ProducerApproval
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

def gateApproval (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  SolanaM.require (len >= 44) Err.invalidInstructionData
  SolanaM.require (UInt64.ofNat xs.length == 9) 6000
  requireNonDup (producer p xs) 6014
  requireNonDup (code p xs) 6014

abbrev verify (p : Ptr) (xs : List SerializedAccSpec) :=
  ProducerCode.verify (producer p xs) (code p xs) (ix p xs+12)

def Approved (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  ProducerRule.check (row s p xs 6) (row s p xs 7) (FundReportInput.key32 (message s p xs len) 12) = none

theorem parts : late p len xs = (do
    FirmEnroll.protocol (gov p xs) (cfg p xs) (program p xs len)
    ProducerEnroll.domain (dom p xs) (program p xs len)
    gateApproval p len xs
    verify p xs : SolanaM Unit) := by
  simp only [late,gateApproval,verify,GovernRole.assoc]

theorem quiet (p len : Ptr) (xs : List SerializedAccSpec) :
    BankTrace.Silent (gateApproval p len xs) := by
  unfold gateApproval
  exact BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
      BankTrace.bind (BankTrace.original _ _) fun _ => BankTrace.original _ _

variable (tab : Table s p xs len) (many : 9 ≤ xs.length) (fr : Scope s v p xs)
include tab many fr

theorem shape (t : SvmState) : gateApproval p len xs v = .ok () t ↔
    (44 ≤ len.toNat ∧ xs.length = 9) ∧ t = v := by
  have a := (retained tab many (i := 6) (by omega) (by decide) (by decide) (by decide) fr).1.info.marker
  have b := (retained tab many (i := 7) (by omega) (by decide) (by decide) (by decide) fr).1.info.marker
  simp only [gateApproval,producer,code,bind_ok_iff,OwnerContext.one,require_ok_iff,
    requireNonDup_ok_iff,beq_iff_eq,decide_eq_true_eq,ge_iff_le,UInt64.le_iff_toNat_le]
  have count : UInt64.ofNat xs.length = 9 ↔ xs.length = 9 := by
    rw [← UInt64.toNat_inj,MakerRoute.countEq tab.wire];rfl
  rw [count]
  constructor
  · rintro ⟨_,⟨len,rfl⟩,_,⟨n,rfl⟩,_,⟨_,rfl⟩,_,rfl⟩
    exact ⟨⟨len,n⟩,rfl⟩
  · rintro ⟨⟨len,n⟩,rfl⟩
    exact ⟨_,⟨len,rfl⟩,_,⟨n,rfl⟩,_,⟨a,rfl⟩,b,rfl⟩

theorem input (space : ProducerSlice.Space v) (fit : 44 ≤ len.toNat) :
    ProducerVerified.Input v (producer p xs) (code p xs) (ix p xs+12)
      (row s p xs 6) (row s p xs 7) (FundReportInput.key32 (message s p xs len) 12) := by
  have high := (BankLayout.instruction tab.wire tab.below).1
  exact ⟨(retained tab many (i := 6) (by omega) (by decide) (by decide) (by decide) fr).1,
    (retained tab many (i := 7) (by omega) (by decide) (by decide) (by decide) fr).1,
    ProducerBank.field (ProducerScope.instruction tab many fr) (Nat.le_trans fr.stack high) 12
      (by rw [message,BankWire.length];exact fit),space⟩

theorem checked (space : ProducerSlice.Space v) :
    Spec v ((gateApproval p len xs >>= fun _ => verify p xs) v) 48
      ((44 ≤ len.toNat ∧ xs.length = 9) ∧ Approved s p xs len) := by
  constructor
  · simp only [GovernProof.Success,bind_ok_iff,OwnerContext.one,shape tab many fr]
    constructor
    · rintro ⟨_,_,⟨ok,rfl⟩,yes⟩
      exact ⟨ok,((ProducerVerified.accepted (input tab many fr space ok.1)).mp yes).1⟩
    · rintro ⟨ok,good⟩
      exact ⟨_,_,⟨ok,rfl⟩,(ProducerVerified.accepted (input tab many fr space ok.1)).mpr ⟨good,rfl⟩⟩
  · intro t hit
    obtain ⟨⟨⟩,_,allow,yes⟩ := (bind_ok_iff ..).mp hit
    obtain ⟨ok,rfl⟩ := (shape tab many fr _).mp allow
    exact ProducerVerified.successFrame (input tab many fr space ok.1) yes

theorem silent (space : ProducerSlice.Space v) :
    observed ((gateApproval p len xs >>= fun _ => verify p xs) v) = traceOf v := by
  cases step : gateApproval p len xs v with
  | err e t =>
    have same := quiet p len xs v
    rw [step] at same
    simp only [Bind.bind,SolanaM.bind,step]
    exact same
  | ok a t =>
    cases a
    obtain ⟨ok,eq⟩ := (shape tab many fr _).mp step
    subst t
    have view := input tab many fr space ok.1
    rw [MakerClock.bind step]
    unfold verify
    cases result : ProducerCode.verify (producer p xs) (code p xs) (ix p xs+12) v with
    | ok a t =>
      cases a
      exact (ProducerVerified.successFrame view result).trace
    | err e t =>
      rcases ProducerVerified.failureFrame view result with ⟨rfl,_⟩|⟨frame,_⟩
      · rfl
      · exact frame.trace

end Program.ProducerApproval
