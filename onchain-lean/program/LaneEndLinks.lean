import LaneEndAddresses

namespace Program.LaneEndLinks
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

def checkBudget (b : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 (data b) 8) == 7) 6004

def checkLane (a l q : Ptr) : SolanaM Unit := do
  requireKeyEq (data l+10) (name a) 2001
  requireKeyEq (data l+46) (name q) 2001
  let active ← loadU8 (data l) 190
  SolanaM.require ((← loadU8 (data l) 8) == 7 && (active == 1 || active == 2)) 6014

def checkPos (m l q : Ptr) : SolanaM Unit := do
  requireKeyEq (data q+10) (name m) 2001
  SolanaM.require ((← loadU8 (data q) 8) == 7 && (← loadU8 (data q) 44) == 0 &&
    (← loadU32 (data q) 53) == (← loadU32 (data l) 42)) 6014

theorem budgetParts :
    LaneEndAccess.budget b l pid = (do
      MakerExit.header b pid 76 0x462906f4ce9d4e28
      budgetKey b l pid
      checkBudget b : SolanaM Unit) := by
  simp only [budgetKey,MakerAddress.verify,GovernRole.assoc]
  rfl

theorem regParts :
    LaneEndAccess.registration o a m pid = (do
      FirmPublish.header a pid 215 0x420dd5c7976ac4e7
      regKey a pid
      checkReg o a m : SolanaM Unit) := by
  simp only [regKey,MakerAddress.verify,GovernRole.assoc]
  rfl

theorem laneParts :
    LaneEndAccess.lane a l q pid = (do
      MakerExit.header l pid 191 0x70a4844a5eb5c000
      FirmLaneLookup.checkKeyOf a l pid
      checkLane a l q : SolanaM Unit) := by
  simp only [FirmLaneLookup.checkKeyOf,MakerAddress.verify,GovernRole.assoc]
  rfl

theorem positionParts :
    LaneEndAccess.position m l q pid = (do
      MakerExit.header q pid 157 0x3e53b672c047a967
      positionKey m l q pid
      checkPos m l q : SolanaM Unit) := by
  simp only [positionKey,MakerAddress.verify,GovernRole.assoc]
  rfl

def LinkedLane (reg lane pos : Raw) :=
  key lane 10 = reg.account.key ∧ key lane 46 = pos.account.key ∧ byte lane 8 = 7 ∧
    ((byte lane 190).toNat = 1 ∨ (byte lane 190).toNat = 2)

def LinkedPos (ma lane pos : Raw) :=
  key pos 10 = ma.account.key ∧ byte pos 8 = 7 ∧ byte pos 44 = 0 ∧
    read pos.data 53 4 = read lane.data 42 4

theorem budgetLink (hb : MakerHeader.Image s b budget) (size : budget.data.length = 76) (t : SvmState) :
    checkBudget b s = .ok () t ↔ byte budget 8 = 7 ∧ t = s := by
  have ver : s.mem (data b+8) = byte budget 8 := AccountImage.asByte hb.bytes 8 (by omega)
  simp [checkBudget,bind_ok_iff,require_ok_iff,ver]
  exact fun _ => eq_comm

theorem laneLink (ha : Address.Stored s (name a) reg.account.key)
    (hl : MakerHeader.Image s l lane) (hq : Address.Stored s (name q) pos.account.key)
    (size : lane.data.length = 191) (t : SvmState) :
    checkLane a l q s = .ok () t ↔ LinkedLane reg lane pos ∧ t = s := by
  have one : AccountImage.KeyAt s (data l+10) (key lane 10) := AccountImage.asKey hl.bytes 10 (by omega)
  have two : AccountImage.KeyAt s (data l+46) (key lane 46) := AccountImage.asKey hl.bytes 46 (by omega)
  have ver : s.mem (data l+8) = byte lane 8 := AccountImage.asByte hl.bytes 8 (by omega)
  have mode : s.mem (data l+190) = byte lane 190 := AccountImage.asByte hl.bytes 190 (by omega)
  have active : (byte lane 190 = 1 ∨ byte lane 190 = 2) ↔
      (byte lane 190).toNat = 1 ∨ (byte lane 190).toNat = 2 := by
    rw [← UInt8.toNat_inj,← UInt8.toNat_inj (b:=2)];rfl
  simp [LinkedLane,checkLane,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff,
    AccountImage.keyEq one ha.bytes.data,AccountImage.keyEq two hq.bytes.data,ver,mode,active,and_assoc]

theorem position (hm : Address.Stored s (name m) ma.account.key)
    (hl : MakerHeader.Image s l lane) (hq : MakerHeader.Image s q pos)
    (full : lane.data.length = 191) (size : pos.data.length = 157) (t : SvmState) :
    checkPos m l q s = .ok () t ↔ LinkedPos ma lane pos ∧ t = s := by
  have own : AccountImage.KeyAt s (data q+10) (key pos 10) := AccountImage.asKey hq.bytes 10 (by omega)
  have ver : s.mem (data q+8) = byte pos 8 := AccountImage.asByte hq.bytes 8 (by omega)
  have live : s.mem (data q+44) = byte pos 44 := AccountImage.asByte hq.bytes 44 (by omega)
  have market : s.readU32 (data q+53) = s.readU32 (data l+42) ↔
      read pos.data 53 4 = read lane.data 42 4 := by
    rw [← UInt32.toNat_inj,← read32 hq.bytes 53 (by omega),← read32 hl.bytes 42 (by omega)]
    rfl
  simp [LinkedPos,checkPos,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff,
    AccountImage.keyEq own hm.bytes.data,ver,live,market,and_assoc]

end Program.LaneEndLinks
