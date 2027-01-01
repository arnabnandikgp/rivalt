import LaneEndPrepare

namespace Program.LaneEndQuiet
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

open BankTrace (Silent bind)
open MakerExitGuard (silentHeader)

theorem budgetStep (b l pid : Ptr) : Silent (LaneEndAccess.budget b l pid) := by
  rw [LaneEndLinks.budgetParts]
  refine BankTrace.bind (silentHeader _ _ _ _) (fun _ =>
    BankTrace.bind (budgetSilent _ _ _) (fun _ => ?_))
  unfold LaneEndLinks.checkBudget
  exact BankTrace.bind (fun _ => rfl) (fun _ => BankTrace.require _ _)

theorem registration (o a m pid : Ptr) : Silent (LaneEndAccess.registration o a m pid) := by
  rw [LaneEndLinks.regParts]
  refine BankTrace.bind (FirmPermitHeader.quiet _ _ _ _) (fun _ =>
    BankTrace.bind (MakerExitLookup.regSilent _ _) (fun _ => ?_))
  unfold checkReg
  refine BankTrace.bind (BankTrace.key _ _ _) (fun _ => BankTrace.bind (BankTrace.key _ _ _) (fun _ => ?_))
  exact BankTrace.bind (fun _ => rfl) (fun _ => BankTrace.bind (fun _ => rfl) (fun _ => BankTrace.require _ _))

theorem laneStep (a l q pid : Ptr) : Silent (LaneEndAccess.lane a l q pid) := by
  rw [LaneEndLinks.laneParts]
  refine BankTrace.bind (silentHeader _ _ _ _) (fun _ =>
    BankTrace.bind (FirmLaneLookup.silent _ _ _) (fun _ => ?_))
  unfold LaneEndLinks.checkLane
  refine BankTrace.bind (BankTrace.key _ _ _) (fun _ => BankTrace.bind (BankTrace.key _ _ _) (fun _ => ?_))
  exact BankTrace.bind (fun _ => rfl) (fun _ => BankTrace.bind (fun _ => rfl) (fun _ => BankTrace.require _ _))

theorem position (m l q pid : Ptr) : Silent (LaneEndAccess.position m l q pid) := by
  rw [LaneEndLinks.positionParts]
  refine BankTrace.bind (silentHeader _ _ _ _) (fun _ =>
    BankTrace.bind (positionSilent _ _ _ _) (fun _ => ?_))
  unfold LaneEndLinks.checkPos
  refine BankTrace.bind (BankTrace.key _ _ _) (fun _ => ?_)
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  exact BankTrace.bind (fun _ => rfl) (fun _ => BankTrace.require _ _)

theorem prefixStep (o m l q : Ptr) : Silent (LaneEndFront.first o m l q) := by
  unfold LaneEndFront.first
  apply BankTrace.bind (BankTrace.signature _ _)
  intro
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  exact BankTrace.bind (fun _ => rfl) (fun _ => BankTrace.require _ _)

theorem prepare (o b a m l q pid : Ptr) : Silent (LaneEndAccess.prepare o b a m l q pid) := by
  rw [LaneEndPrepare.parts]
  unfold LaneEndPrepare.ownerSteps LaneEndPrepare.last
  apply BankTrace.bind (prefixStep _ _ _ _)
  intro
  apply BankTrace.bind (budgetStep _ _ _)
  intro
  apply BankTrace.bind (registration _ _ _ _)
  intro
  apply BankTrace.bind (MakerExitGuard.silentMargin _ _ _ _)
  intro
  exact BankTrace.bind (laneStep _ _ _ _) (fun _ => position _ _ _ _)

theorem refused {code : Ptr} (err : LaneEndFront.prepare p pid xs s = .err code t) :
    traceOf t = traceOf s := by
  have tr := prepare (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
    (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5) pid s
  unfold LaneEndFront.prepare at err
  rw [err] at tr
  exact tr

end Program.LaneEndQuiet
