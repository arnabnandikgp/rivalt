import LaneCashRuntime
import BankReleaseRecord

namespace Program.LaneCashRights
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts roles writable issued isolated directory market)
open Governance (field)
open LaneCashSerialInput (shardOK)
open LaneEndAuthority (RegOK LaneOK PosOK)
open LaneEndWire (budgetSeeds budgetTag isoTag)
open MakerExitBound (MarginOK)
open LaneCashLocalChecks (Empty)
open LaneCashRuntime (Domain Risk)
open LaneEndLinks (LinkedLane LinkedPos)
variable {a : Accounts} {p m l b r lane : Ptr} {keys : Nat → Key} {budget : Raw} {e : FirmRule.Env}

def Budget (e : FirmRule.Env) (budget lane : Raw) :=
  FirmPermitHeader.Valid budget e.clearing 76 0x462906f4ce9d4e28 ∧
  e.address (budgetSeeds budget lane) = some budget.account.key ∧ byte budget 8 = 7

def Maker (e : FirmRule.Env) (a : Accounts) :=
  RegOK e a.owner a.registration a.margin ∧ key a.registration 14 = a.domain.account.key ∧
  MarginOK (LaneEndAuthority.env e) a.owner a.registration a.margin ∧ Empty a.margin ∧
  LaneOK e a.registration a.lane a.position ∧ byte a.lane 190 = 1 ∧
  PosOK e a.margin a.lane a.position ∧ read a.position.data 42 2 = 0 ∧ Budget e a.budget a.lane

def Required (e : FirmRule.Env) (a : Accounts) :=
  a.owner.signer = true ∧ Domain e a.domain ∧ Maker e a ∧
    Risk e a.domain a.position a.layout a.execution

theorem marketFields (ls : a.lane.data.length = 191) (ps : a.position.data.length = 157) :
    read a.position.data 53 4 = read a.lane.data 42 4 ↔ field a.position 53 4 = market a := by
  constructor
  · intro eq
    rw [market,← (BankReleaseRecord.bytes _ _ _ (by omega)).1,
      ← (BankReleaseRecord.bytes _ _ _ (by omega)).1,eq]
  · exact fun eq => congrArg decode eq

theorem maker :
    (Domain e a.domain ∧ Maker e a) ↔
      a.margin.account.writable = true ∧ a.lane.account.writable = true ∧
      a.position.account.writable = true ∧ issued e a = true ∧ LaneCashWire.root e a = true ∧
      isolated e a = true := by
  have b : encode 8 (0x462906f4ce9d4e28 : Ptr).toNat = budgetTag := by rfl
  have r : encode 8 (0x420dd5c7976ac4e7 : Ptr).toNat = MakerExitRule.tag := by rfl
  have m : encode 8 (0x30a1c450c38e1198 : Ptr).toNat = MakerExitRequest.marginTag := by rfl
  have l : encode 8 (0x70a4844a5eb5c000 : Ptr).toNat = FirmWriteRule.laneTag := by rfl
  have p : encode 8 (0x3e53b672c047a967 : Ptr).toNat = isoTag := by rfl
  have eq := marketFields (a:=a)
  have one : byte a.lane 190 = 1 → (byte a.lane 190).toNat = 1 := fun h => by rw [h];rfl
  simp only [Domain,Maker,Budget,RegOK,MarginOK,LaneOK,PosOK,LaneEndAuthority.env,LaneCashLocalChecks.Empty,
    MakerExitHeader.Valid,FirmPermitHeader.Valid,MakerExitIdentity.Registration,
    MakerExitIdentity.Margin,LinkedLane,LinkedPos,issued,LaneCashWire.root,isolated,
    FirmWriteRule.records,FirmWriteRule.registered,FirmWriteRule.record,
    Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,b,r,m,l,p,
    show (76:Ptr).toNat = 76 by rfl,show (215:Ptr).toNat = 215 by rfl,
    show (1698:Ptr).toNat = 1698 by rfl,show (191:Ptr).toNat = 191 by rfl,
    show (157:Ptr).toNat = 157 by rfl]
  grind only

theorem equivalent (keys : ((roles a).map (·.account.key)).Nodup) :
    Required e a ↔ LaneCashCurrent.authorized e a := by
  have mk := maker (e:=e) (a:=a)
  have link : isolated e a = true → field a.position 53 4 = market a := by
    simp only [isolated,Bool.and_eq_true,beq_iff_eq]
    grind only
  simp only [Required,LaneCashCurrent.authorized,keys,true_and,writable,Risk,directory,
    shardOK,LaneCashPrior.shard,Bool.and_eq_true,beq_iff_eq] at *
  grind only

end Program.LaneCashRights
