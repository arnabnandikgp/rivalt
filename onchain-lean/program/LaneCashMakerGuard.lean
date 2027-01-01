import LaneCashBookGuard

namespace Program.LaneCashMakerGuard
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountView (dataPtr keyPtr)
open GovernInput (Frame keyAfter compose)
open GovernCheck (Spec combine before)
open BankTable (record)
open LaneCashSerial (fixedRows)
open LaneEndAuthority (LaneOK PosOK)
open MakerExitBound (MarginOK)
open LaneCashLocalChecks (Empty margin)
open LaneCashRights (Budget Maker)
open LaneCashFixed (View raw flag)
open LaneCashBookGuard (Services tail tailSpec)
variable {s t u : SvmState} {p len pid b d reg o ma pos lane : Ptr} {xs : List SerializedAccSpec}
    {i : Nat} {owner dom : Raw} {e : FirmRule.Env}

def live (reg ma lane pos b pid : Ptr) : SolanaM Unit := do
  margin (dataPtr ma)
  LaneEndAccess.lane reg lane pos pid
  tail ma lane pos b pid

def run (o d reg ma lane pos b pid : Ptr) : SolanaM Unit := do
  LaneEndAccess.registration o reg ma pid
  requireKeyEq (dataPtr reg+14) (keyPtr d) 2001
  MakerExit.margin o reg ma pid
  live reg ma lane pos b pid

variable (v : View s p len pid xs e) (svc : Services s p pid xs e)
include v svc

theorem liveSpec (fr : Frame s t 280) (full : (record s p xs 2).data.length = 215)
    (root : MarginOK (LaneEndAuthority.env e) (record s p xs 0) (record s p xs 2) (record s p xs 3)) :
    Spec t (live (accPtr p xs 2) (accPtr p xs 3) (accPtr p xs 4)
      (accPtr p xs 5) (accPtr p xs 6) pid t) 360
      (Empty (record s p xs 3) ∧
       LaneOK e (record s p xs 2) (record s p xs 4) (record s p xs 5) ∧
       byte (record s p xs 4) 190 = 1 ∧
       PosOK e (record s p xs 3) (record s p xs 4) (record s p xs 5) ∧
       read (record s p xs 5).data 42 2 = 0 ∧ Budget e (record s p xs 6) (record s p xs 4)) := by
  have space := v.space
  have level := fr.level
  have reg := raw v fr (i:=2) (by decide)
  have ma := raw v fr (i:=3) (by decide)
  have ln := raw v fr (i:=4) (by decide)
  have ps := raw v fr (i:=5) (by decide)
  have checked := LaneEndAuthority.laneSpec (reg:=record s p xs 2) (pos:=record s p xs 5)
    (e:=e) reg.info.address ln ps.info.address (keyAfter v.program fr)
    (flag v fr (by decide)) (by omega) (svc.lane t fr full)
  unfold live
  apply before (LaneCashLocalChecks.root ma.bytes root.1.2.2.1 root.2.2.2.2.2.2.2)
  exact combine checked (fun u op f => tailSpec v svc (compose fr f) (checked.iff.mp ⟨u,op⟩).1.2.2.1)

theorem spec (fr : Frame s t 88) :
    Spec t (run (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
      (accPtr p xs 4) (accPtr p xs 5) (accPtr p xs 6) pid t) 552 (Maker e (fixedRows s p xs)) := by
  have space := v.space
  have level := fr.level
  have who := raw v fr (i:=0) (by decide)
  have reg := raw v fr (i:=2) (by decide)
  have ma := raw v fr (i:=3) (by decide)
  have registered := LaneEndAuthority.regSpec (owner:=record s p xs 0) (ma:=record s p xs 3)
    (e:=e) who.info.address reg ma.info.address (keyAfter v.program fr) (by omega)
    (svc.registration t fr)
  unfold run Maker
  refine combine (b:=464) registered ?_
  intro u op delta
  have depth := delta.level
  have next := compose fr delta
  have full : (record s p xs 2).data.length = 215 := (registered.iff.mp ⟨u,op⟩).1.2.1
  have dom := raw v next (i:=1) (by decide)
  have reg' := raw v next (i:=2) (by decide)
  have linked (w : SvmState) :
      requireKeyEq (dataPtr (accPtr p xs 2)+14) (keyPtr (accPtr p xs 1)) 2001 u = .ok () w ↔
      key (record s p xs 2) 14 = (record s p xs 1).account.key ∧ w = u := by
    rw [requireKeyEq_ok_iff]
    exact and_congr (AccountImage.keyEq (AccountImage.asKey reg'.bytes 14 (by omega))
      dom.info.address.bytes.data) Iff.rfl
  have parent := MakerExitBound.marginSpec (owner:=record s p xs 0) (e:=LaneEndAuthority.env e)
    (keyAfter who.info.address delta) reg' (MakerHeader.later ma delta)
    (keyAfter v.program next) (flag v next (by decide)) (by omega) full (svc.margin u next full)
  apply before linked
  exact combine parent (fun w ok f => liveSpec v svc (compose next f) full (parent.iff.mp ⟨w,ok⟩))

end Program.LaneCashMakerGuard
