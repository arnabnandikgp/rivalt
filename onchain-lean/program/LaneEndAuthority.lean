import LaneEndLinks

namespace Program.LaneEndAuthority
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
open LaneEndLinks (LinkedLane LinkedPos)
open MakerExitHeader (Valid header)

def env (e : FirmRule.Env) : MakerExitRequest.Env := ⟨e.clearing,e.address⟩

def BudgetOK (e : FirmRule.Env) (budget lane : Raw) :=
  Valid budget e.clearing 76 0x462906f4ce9d4e28 ∧
    e.address (budgetSeeds budget lane) = some budget.account.key ∧ byte budget 8 = 7

def RegOK (e : FirmRule.Env) (owner reg ma : Raw) :=
  FirmPermitHeader.Valid reg e.clearing 215 0x420dd5c7976ac4e7 ∧
    e.address (registrationSeeds reg) = some reg.account.key ∧ MakerExitIdentity.Registration owner reg ma

def LaneOK (e : FirmRule.Env) (reg lane pos : Raw) :=
  Valid lane e.clearing 191 0x70a4844a5eb5c000 ∧
    e.address (laneSeeds reg lane) = some lane.account.key ∧ LinkedLane reg lane pos

def PosOK (e : FirmRule.Env) (ma lane pos : Raw) :=
  Valid pos e.clearing 157 0x3e53b672c047a967 ∧
    e.address (isoSeeds ma lane pos) = some pos.account.key ∧ LinkedPos ma lane pos

def Rights (e : FirmRule.Env) (owner budget reg ma lane pos : Raw) :=
  owner.signer = true ∧ lane.data.length = 191 ∧
    BudgetOK e budget lane ∧ RegOK e owner reg ma ∧ MakerExitBound.MarginOK (env e) owner reg ma ∧
    LaneOK e reg lane pos ∧ PosOK e ma lane pos

theorem budgetSpec (hb : MakerHeader.Image s b budget) (prog : Address.Stored s pid e.clearing)
    (w : s.readU8 (b+ABI.accIsWritableOffset) ≠ 0 ↔ budget.account.writable = true)
    (room : 112 ≤ s.stackSp.toNat)
    (svc : budget.data.length = 76 → budgetResult s b l pid = e.address (budgetSeeds budget lane)) :
    Spec s (LaneEndAccess.budget b l pid s) 112 (BudgetOK e budget lane) := by
  rw [LaneEndLinks.budgetParts]
  apply MakerBound.guarded (header hb prog w (by decide))
  intro good
  have size : budget.data.length = 76 := good.2.2.1
  have result := budgetLookup (l:=l) (pid:=pid) hb.info.address room
  rw [svc size] at result
  exact combine result (fun _ _ fr => asSpec (LaneEndLinks.budgetLink (MakerHeader.later hb fr) size))

theorem regSpec (who : Address.Stored s (name o) owner.account.key)
    (ha : MakerHeader.Image s a reg) (hm : Address.Stored s (name m) ma.account.key)
    (prog : Address.Stored s pid e.clearing) (room : 88 ≤ s.stackSp.toNat)
    (svc : reg.data.length = 215 → regResult s a pid = e.address (registrationSeeds reg)) :
    Spec s (LaneEndAccess.registration o a m pid s) 88 (RegOK e owner reg ma) := by
  rw [LaneEndLinks.regParts]
  apply MakerBound.guarded (FirmPermitHeader.header ha prog (by decide))
  intro good
  have size : reg.data.length = 215 := good.2.1
  have result := MakerExitLookup.regLookup (pid:=pid) ha.info.address room
  rw [svc size] at result
  exact combine result (fun _ _ fr => asSpec (MakerExitIdentity.registration
    (owner:=owner) (m:=ma) (keyAfter who fr) (MakerHeader.later ha fr) (keyAfter hm fr) size))

theorem laneSpec (ha : Address.Stored s (name a) reg.account.key)
    (hl : MakerHeader.Image s l lane) (hq : Address.Stored s (name q) pos.account.key)
    (prog : Address.Stored s pid e.clearing)
    (w : s.readU8 (l+ABI.accIsWritableOffset) ≠ 0 ↔ lane.account.writable = true)
    (room : 128 ≤ s.stackSp.toNat)
    (svc : lane.data.length = 191 → FirmLaneLookup.result s a l pid = e.address (laneSeeds reg lane)) :
    Spec s (LaneEndAccess.lane a l q pid s) 128 (LaneOK e reg lane pos) := by
  rw [LaneEndLinks.laneParts]
  apply MakerBound.guarded (header hl prog w (by decide))
  intro good
  have size : lane.data.length = 191 := good.2.2.1
  have result := FirmLaneLookup.lookup (a:=a) (pid:=pid) hl.info.address room
  rw [svc size] at result
  exact combine result (fun _ _ fr => asSpec (LaneEndLinks.laneLink (reg:=reg) (pos:=pos)
    (keyAfter ha fr) (MakerHeader.later hl fr) (keyAfter hq fr) size))

theorem positionSpec (hm : Address.Stored s (name m) ma.account.key)
    (hl : MakerHeader.Image s l lane) (hq : MakerHeader.Image s q pos)
    (prog : Address.Stored s pid e.clearing)
    (w : s.readU8 (q+ABI.accIsWritableOffset) ≠ 0 ↔ pos.account.writable = true)
    (room : 120 ≤ s.stackSp.toNat) (full : lane.data.length = 191)
    (svc : pos.data.length = 157 → positionResult s m l q pid = e.address (isoSeeds ma lane pos)) :
    Spec s (LaneEndAccess.position m l q pid s) 120 (PosOK e ma lane pos) := by
  rw [LaneEndLinks.positionParts]
  apply MakerBound.guarded (header hq prog w (by decide))
  intro good
  have size : pos.data.length = 157 := good.2.2.1
  have result := positionLookup (m:=m) (l:=l) (pid:=pid) hq.info.address room
  rw [svc size] at result
  exact combine result (fun _ _ fr => asSpec (LaneEndLinks.position (ma:=ma)
    (keyAfter hm fr) (MakerHeader.later hl fr) (MakerHeader.later hq fr) full size))

theorem equivalent :
    Rights e owner budget reg ma lane pos ↔
      permitted e owner budget reg ma lane pos = true ∧
      ((byte lane 190).toNat = 1 ∨ (byte lane 190).toNat = 2) ∧ byte pos 44 = 0 := by
  have b : encode 8 (0x462906f4ce9d4e28 : Ptr).toNat = budgetTag := by rfl
  have r : encode 8 (0x420dd5c7976ac4e7 : Ptr).toNat = MakerExitRule.tag := by rfl
  have m : encode 8 (0x30a1c450c38e1198 : Ptr).toNat = MakerExitRequest.marginTag := by rfl
  have l : encode 8 (0x70a4844a5eb5c000 : Ptr).toNat = FirmWriteRule.laneTag := by rfl
  have p : encode 8 (0x3e53b672c047a967 : Ptr).toNat = isoTag := by rfl
  simp only [Rights,BudgetOK,RegOK,MakerExitBound.MarginOK,LaneOK,PosOK,env,LinkedLane,LinkedPos,
    Valid,FirmPermitHeader.Valid,MakerExitIdentity.Registration,MakerExitIdentity.Margin,
    permitted,FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,b,r,m,l,p,
    show (76:Ptr).toNat = 76 by rfl,show (215:Ptr).toNat = 215 by rfl,
    show (1698:Ptr).toNat = 1698 by rfl,show (191:Ptr).toNat = 191 by rfl,
    show (157:Ptr).toNat = 157 by rfl]
  grind

end Program.LaneEndAuthority
