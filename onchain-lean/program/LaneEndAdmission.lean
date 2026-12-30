import LaneEndQuiet

namespace Program.LaneEndAdmission
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts MakerDynamic GovernInput GovernCheck
variable {o b a m l q p pid len : Ptr} {owner budget reg : Raw}
    {e : FirmRule.Env} {xs : List SerializedAccSpec} {keys : Nat → Key} {id : Key}
open LaneEndAddresses
open MakerExitLookup (regKey regResult marginResult)
open MakerExitHeader (checkReg)
open MakerExitRequest (registrationSeeds marginSeeds)
open FirmWriteRule (laneSeeds)
open LaneEndAuthority (BudgetOK RegOK LaneOK PosOK Rights env)
open BankTable (record descriptor)
variable {i used : Nat}
open LaneEndFront (Context rights prepare)
open LaneEndCompare (allowed)
open LaneEndResponse (witnesses forecast)
open BankTable (records)
open LaneEndOutcome (Receipt)
variable {find : List Bytes → Option Key} {ix : Bytes} {n : Ptr} {k : Bool} {z : LaneEndWitness.Extra} {op : SolanaM Unit}

def Closed (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  (¬ ((byte (record s p xs 4) 190).toNat = 1 ∨ (byte (record s p xs 4) 190).toNat = 2)) ∨
    byte (record s p xs 5) 44 ≠ 0

theorem inactive (bad : Closed s p xs) (k : Bool) (z : LaneEndWitness.Extra) :
    LaneEndRule.withdrawable (forecast s p xs z) k = false := by
  apply Bool.eq_false_iff.mpr
  intro ok
  simp only [LaneEndRule.withdrawable,LaneEndResponse.forecast,initial,
    Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq,Bool.not_eq_true',bne_eq_false_iff_eq] at ok
  exact bad.elim (fun no => no ok.1.1.1.1.1.1) (fun no => no ok.1.1.1.1.1.2)

def Rejected (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : FirmRule.Env)
    (find : List Bytes → Option Key) (ix : Bytes) :=
  LaneEndHost.run e find ix (records s p xs) = none ∧
    LaneEndHost.attempted e find ix (records s p xs) = []

theorem absent (no : LaneEndHost.prepare e find ix (records s p xs) = none) :
    Rejected s p xs e find ix := by
  unfold Rejected LaneEndHost.run LaneEndHost.attempted
  rw [no]
  exact ⟨rfl,rfl⟩

theorem unauthorized (many : 6 ≤ xs.length) (no : allowed s p xs e ≠ true) :
    Rejected s p xs e find ix := by
  apply absent
  rw [LaneEndBankRead.rows many]
  unfold allowed at no
  simp [LaneEndHost.prepare,guard,no]

theorem closed (no : Closed s p xs)
    (prepared : LaneEndHost.prepare e find ix (records s p xs) =
      some (LaneEndCompare.request s p xs k z)) :
    Rejected s p xs e find ix := by
  let req := LaneEndCompare.request s p xs k z
  have bad : LaneEndRule.withdrawable (LaneEndHost.state req) req.keep = false := inactive no k z
  have plan := LaneEndRule.refused.mpr (Or.inl bad)
  refine ⟨?_,(LaneEndCompare.attempts prepared plan).trans ?_⟩
  · change LaneEndHost.prepare e find ix (records s p xs) = some req at prepared
    simp only [LaneEndHost.run,prepared,Option.bind_eq_bind,Option.bind_some,plan,Option.bind_none]
  · change LaneEndResponse.attempted req.margin req.pos (LaneEndHost.state req) req.keep = []
    simp [LaneEndResponse.attempted,bad]

theorem reject (many : 6 ≤ xs.length) (no : ¬ rights s p xs e) :
    Rejected s p xs e find ix := by
  by_cases access : allowed s p xs e = true
  · have down : Closed s p xs := by
      unfold rights at no
      rw [LaneEndAuthority.equivalent] at no
      unfold Closed
      by_cases active : (byte (record s p xs 4) 190).toNat = 1 ∨ (byte (record s p xs 4) 190).toNat = 2
      · exact .inr (fun live => no ⟨access,active,live⟩)
      · exact .inl active
    cases prep : LaneEndHost.prepare e find ix (records s p xs) with
    | none => exact absent prep
    | some req =>
      have shape := prep
      rw [LaneEndBankRead.rows many] at shape
      simp [LaneEndHost.prepare,guard,Option.bind_eq_some_iff] at shape
      obtain ⟨_,_,_,w,_,rfl⟩ := shape
      exact closed (z:=w) (k:=ix.take 8 == selector true) down prep
  · exact unauthorized many access

theorem receipt {code : Ptr} (no : Rejected s p xs e find ix) (err : op s = .err code t)
    (silent : traceOf t = traceOf s) :
    Receipt s p len xs e find ix (op s) :=
  LaneEndOutcome.refusal no.1 (LaneEndAfterPay.silent err silent) rfl no.2

end Program.LaneEndAdmission
