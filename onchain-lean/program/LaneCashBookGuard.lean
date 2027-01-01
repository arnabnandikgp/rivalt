import LaneCashFixed

namespace Program.LaneCashBookGuard
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountView (dataPtr)
open GovernInput (Frame keyAfter compose)
open GovernCheck (Spec combine asSpec before)
open BankTable (record)
open LaneEndAuthority (PosOK)
open LaneEndAddresses (budgetKey budgetResult budgetLookup positionResult)
open LaneEndWire (budgetSeeds isoSeeds)
open MakerExitLookup (regResult marginResult)
open MakerExitRequest (registrationSeeds marginSeeds)
open FirmWriteRule (laneSeeds)
open LaneCashLocalChecks (margin active shard)
open LaneCashRights (Budget)
open LaneCashFixed (View raw flag)
variable {s t u : SvmState} {p len pid l b ma pos lane : Ptr} {xs : List SerializedAccSpec}
    {i : Nat} {x budget : Raw} {e : FirmRule.Env}

structure Services (s : SvmState) (p pid : Ptr) (xs : List SerializedAccSpec) (e : FirmRule.Env) : Prop where
  registration : ∀ t, Frame s t 88 → (record s p xs 2).data.length = 215 →
    regResult t (accPtr p xs 2) pid = e.address (registrationSeeds (record s p xs 2))
  margin : ∀ t, Frame s t 176 → (record s p xs 2).data.length = 215 →
    (record s p xs 3).data.length = 1698 →
    marginResult t (accPtr p xs 0) (accPtr p xs 2) (accPtr p xs 3) pid =
      e.address (marginSeeds (record s p xs 0) (record s p xs 2) (record s p xs 3))
  lane : ∀ t, Frame s t 280 → (record s p xs 2).data.length = 215 →
    (record s p xs 4).data.length = 191 →
    FirmLaneLookup.result t (accPtr p xs 2) (accPtr p xs 4) pid =
      e.address (laneSeeds (record s p xs 2) (record s p xs 4))
  position : ∀ t, Frame s t 408 → (record s p xs 4).data.length = 191 →
    (record s p xs 5).data.length = 157 →
    positionResult t (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5) pid =
      e.address (isoSeeds (record s p xs 3) (record s p xs 4) (record s p xs 5))
  budget : ∀ t, Frame s t 528 → (record s p xs 4).data.length = 191 →
    (record s p xs 6).data.length = 76 →
    budgetResult t (accPtr p xs 6) (accPtr p xs 4) pid =
      e.address (budgetSeeds (record s p xs 6) (record s p xs 4))

theorem parts :
    LaneCashGuard.budget b l pid = (do
      FirmPublish.header b pid 76 0x462906f4ce9d4e28
      budgetKey b l pid
      LaneEndLinks.checkBudget b : SolanaM Unit) := by
  simp only [budgetKey,MakerAddress.verify,GovernRole.assoc]
  rfl

theorem budgetSpec (hb : MakerHeader.Image s b budget) (prog : Address.Stored s pid e.clearing)
    (room : 112 ≤ s.stackSp.toNat)
    (svc : budget.data.length = 76 → budgetResult s b l pid = e.address (budgetSeeds budget x)) :
    Spec s (LaneCashGuard.budget b l pid s) 112 (Budget e budget x) := by
  rw [parts]
  apply MakerBound.guarded (FirmPermitHeader.header hb prog (by decide))
  intro good
  have size : budget.data.length = 76 := good.2.1
  have result := budgetLookup (l:=l) (pid:=pid) hb.info.address room
  rw [svc size] at result
  exact combine result (fun _ _ fr => asSpec (LaneEndLinks.budgetLink (MakerHeader.later hb fr) size))

def tail (ma l pos b pid : Ptr) : SolanaM Unit := do
  active (dataPtr l)
  LaneEndAccess.position ma l pos pid
  shard (dataPtr pos)
  LaneCashGuard.budget b l pid

variable (v : View s p len pid xs e) (svc : Services s p pid xs e)
include v svc

theorem tailSpec (fr : Frame s t 408) (full : (record s p xs 4).data.length = 191) :
    Spec t (tail (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5) (accPtr p xs 6) pid t) 232
      (byte (record s p xs 4) 190 = 1 ∧
        PosOK e (record s p xs 3) (record s p xs 4) (record s p xs 5) ∧
        read (record s p xs 5).data 42 2 = 0 ∧ Budget e (record s p xs 6) (record s p xs 4)) := by
  have room := v.space
  have depth := fr.level
  have ln := raw v fr (i:=4) (by decide)
  have ps := raw v fr (i:=5) (by decide)
  have root := raw v fr (i:=3) (by decide)
  have checked := LaneEndAuthority.positionSpec (ma:=record s p xs 3) (e:=e)
    root.info.address ln ps (keyAfter v.program fr) (flag v fr (by decide))
    (by omega) full (svc.position t fr full)
  unfold tail
  apply before (LaneCashLocalChecks.live ln.bytes full)
  refine combine (b:=112) checked ?_
  intro u op step
  have next := compose fr step
  have level := step.level
  have size : (record s p xs 5).data.length = 157 := (checked.iff.mp ⟨u,op⟩).1.2.2.1
  apply before (LaneCashLocalChecks.localOnly (raw v next (i:=5) (by decide)).bytes size)
  exact budgetSpec (e:=e) (raw v next (by decide)) (keyAfter v.program next) (by omega)
    (svc.budget u next full)

end Program.LaneCashBookGuard
